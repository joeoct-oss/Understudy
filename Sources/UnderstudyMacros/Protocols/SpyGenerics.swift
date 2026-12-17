//
//  SpyGenerics.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// What a protocol's associated types become in its spy: a generic parameter for each, with its
/// inherited constraints, a `where` clause with the protocol's and the associated types' `where`
/// clauses, and a `typealias` for each associated type a clause fixes to one type, since a generic
/// parameter fixed to one type is an error in the Swift 6 language mode.
struct SpyGenerics {
    /// An associated type the spy keeps generic.
    struct Parameter {
        /// The associated type's name, which the generic parameter takes.
        let name: String
        /// The constraints it inherits, and `Sendable` when the spy stores it across tasks.
        let constraints: [String]
    }

    /// An associated type a `where` clause fixes to one type, such as `ID` in `where ID == Int`.
    struct Alias {
        /// The associated type's name, which the `typealias` takes.
        let name: String
        /// The type the clause fixes it to, such as `Int`.
        let type: String
    }

    /// A requirement for the spy's `where` clause, with the place in the protocol it comes from.
    private struct Clause {
        /// What a refusal of it points to: the requirement or the constraint as written.
        let origin: Syntax
        /// The requirement, with `Self.Item` written `Item`.
        let requirement: GenericRequirementSyntax
    }

    /// The generics of a protocol with no associated types: none.
    static let none = Self()

    /// Whether the protocol declares associated types, whether or not they stay generic.
    let hasAssociatedTypes: Bool
    /// The spy's generic parameters, in the order the protocol declares its associated types.
    let parameters: [Parameter]
    /// The associated types a clause fixes, in the order the protocol declares them.
    let aliases: [Alias]
    // `var` because `requiring(_:)` adds those a caller knows the spy needs, such as
    // `Model.Key: Sendable`, to a copy.
    /// The requirements of the spy's `where` clause, such as `Page.Element == Post`.
    private(set) var requirements: [String]

    /// The spy's generic parameters, such as `<Item: Equatable>`; empty when it has none.
    var parameterClause: String {
        guard !parameters.isEmpty else {
            return ""
        }
        let written = parameters.map { parameter in
            parameter.constraints.isEmpty
                ? parameter.name
                : parameter.name + ": " + parameter.constraints.joined(separator: " & ")
        }
        return "<" + written.joined(separator: ", ") + ">"
    }

    /// The spy's `where` clause, with a space before it, such as ` where Item: Codable`; empty
    /// when it has none.
    var whereClause: String {
        requirements.isEmpty ? "" : " where " + requirements.joined(separator: ", ")
    }

    /// Reads the associated types of `declaration` and the `where` clauses that constrain them,
    /// with `Sendable` added to each generic parameter when `isSendable`, and to those named in
    /// `sendableParameters` otherwise, and `Hashable` to those named in `hashableParameters`,
    /// such as the `ID` an `Identifiable` protocol redeclares. `inheritedNames` are associated
    /// types a parent declares, such as `Identifiable`'s `ID`, which a clause such as
    /// `where ID == Item` fixes like the protocol's own. `implicitParameters` are inherited ones
    /// the protocol names, such as the `ID` of `var id: ID { get }`, which the spy keeps generic,
    /// after its own, unless a clause fixes them. A protocol `where` clause with no associated
    /// types next to it is left out, as before. Refuses a clause that names `Self`, since the spy
    /// can't promise a conformance it doesn't write.
    init(
        of declaration: ProtocolDeclSyntax,
        isSendable: Bool,
        sendableParameters: Set<String> = [],
        hashableParameters: Set<String> = [],
        inheritedNames: [String] = [],
        implicitParameters: [String] = []
    ) throws {
        let declared = declaration.memberBlock.members.compactMap { member in
            member.decl.as(AssociatedTypeDeclSyntax.self)
        }
        let declaredNames = declared.map(\.name.text)
        let implicit = implicitParameters.filter { name in !declaredNames.contains(name) }
        guard !declared.isEmpty || !implicit.isEmpty else {
            self = .none
            return
        }
        let protocolName = declaration.name.text
        let written = try Self.whereClauses(of: declaration, declared, in: protocolName)
        let names = declaredNames + inheritedNames.filter { name in !declaredNames.contains(name) }
        let (reader, kept) = ClauseReader.read(written, requirement: \.requirement, names: names)
        let fixed = reader.fixed
        aliases = names.compactMap { name in
            fixed[name].map { type in Alias(name: name, type: type.trimmedDescription) }
        }
        let candidates = Set(declaredNames + implicit)
        let generic = candidates.subtracting(fixed.keys)
        let sendable = Self.reached(from: sendableParameters, through: fixed, among: candidates)
        let hashable = Self.aliased(from: hashableParameters, through: fixed)
        // An implicit parameter is read like an associated type declared with no constraints.
        let parameterTypes = declared + implicit.map { name in AssociatedTypeDeclSyntax(name: .identifier(name)) }
        parameters = try Self.parameters(
            for: parameterTypes.filter { associated in generic.contains(associated.name.text) },
            reader: reader,
            in: protocolName,
            sendable: isSendable ? candidates : sendable,
            hashable: hashable
        )
        let fixedConstraints = try declared.filter { associated in fixed[associated.name.text] != nil }
            .flatMap { associated in try Self.constraintClauses(of: associated, in: protocolName) }
        let spyClauses = kept + fixedConstraints
        requirements = try spyClauses.compactMap { clause in
            try Self.spyRequirement(for: clause, reader: reader, generic: generic, in: protocolName)
        }
        hasAssociatedTypes = true
        try checkSameTypes(of: spyClauses, reader: reader, in: protocolName)
    }

    /// The generics of a protocol with no associated types.
    private init() {
        hasAssociatedTypes = false
        parameters = []
        aliases = []
        requirements = []
    }

    /// The requirements of the `where` clauses of `declaration` and its `declared` associated
    /// types, with each `Self.Item` written `Item`.
    private static func whereClauses(
        of declaration: ProtocolDeclSyntax,
        _ declared: [AssociatedTypeDeclSyntax],
        in protocolName: String
    ) throws -> [Clause] {
        let whereClauses = [declaration.genericWhereClause] + declared.map(\.genericWhereClause)
        return try whereClauses.compactMap(\.self).flatMap(\.requirements).map { requirement in
            let rewritten = try withoutSelf(requirement, in: protocolName, written: "a where clause")
            return Clause(origin: Syntax(requirement), requirement: rewritten)
        }
    }

    /// The generic parameters for `associatedTypes`, with `Sendable` on those named in `sendable`
    /// and `Hashable` on those named in `hashable`.
    private static func parameters(
        for associatedTypes: [AssociatedTypeDeclSyntax],
        reader: ClauseReader,
        in protocolName: String,
        sendable: Set<String>,
        hashable: Set<String>
    ) throws -> [Parameter] {
        try associatedTypes.map { associated in
            try parameter(
                for: associated,
                reader: reader,
                in: protocolName,
                isSendable: sendable.contains(associated.name.text),
                isHashable: hashable.contains(associated.name.text)
            )
        }
    }

    /// The generic parameter for an associated type, with its inherited constraints written for
    /// the spy, `Hashable` when `isHashable` and it isn't marked so already, and `Sendable` when
    /// `isSendable` and it isn't marked so already.
    private static func parameter(
        for associated: AssociatedTypeDeclSyntax,
        reader: ClauseReader,
        in protocolName: String,
        isSendable: Bool,
        isHashable: Bool
    ) throws -> Parameter {
        // `var` because `Hashable` and `Sendable` join the written constraints when asked for.
        var constraints = try (associated.inheritanceClause?.inheritedTypes ?? []).map { inherited in
            try reader.substituted(withoutSelf(inherited.type, in: protocolName, written: "a constraint"))
                .trimmedDescription
        }
        let isMarkedHashable = constraints.contains { constraint in
            constraint == "Hashable" || constraint == "Swift.Hashable"
        }
        if isHashable, !isMarkedHashable {
            constraints.insert(GeneratedName.hashable, at: 0)
        }
        let isMarkedSendable = constraints.contains { constraint in
            constraint == "Sendable" || constraint == "Swift.Sendable"
        }
        if isSendable, !isMarkedSendable {
            constraints.append(GeneratedName.sendable)
        }
        return Parameter(name: associated.name.text, constraints: constraints)
    }

    /// The inherited constraints of a fixed associated type, as requirements on it, so that one
    /// on another associated type, such as `Right: Hashable` with `Right == Left`, reaches `Left`.
    private static func constraintClauses(
        of associated: AssociatedTypeDeclSyntax,
        in protocolName: String
    ) throws -> [Clause] {
        try (associated.inheritanceClause?.inheritedTypes ?? []).map { inherited in
            let constraint = try withoutSelf(inherited.type, in: protocolName, written: "a constraint")
            let conformance = ConformanceRequirementSyntax(
                leftType: IdentifierTypeSyntax(name: .identifier(associated.name.text)),
                colon: .colonToken(trailingTrivia: .space),
                rightType: constraint.trimmed
            )
            return Clause(
                origin: Syntax(inherited.type),
                requirement: GenericRequirementSyntax(requirement: .conformanceRequirement(conformance))
            )
        }
    }

    /// The text `clause` has in the spy's `where` clause once each fixed associated type in it is
    /// written as its type, or `nil` when it constrains none of the `generic` parameters. Refuses
    /// one whose subject is a fixed type but that names a generic parameter, such as
    /// `[Int]: Sequence<Item>`, which a `where` clause can't say.
    private static func spyRequirement(
        for clause: Clause,
        reader: ClauseReader,
        generic: Set<String>,
        in protocolName: String
    ) throws -> String? {
        let substituted = reader.substituted(clause.requirement)
        let text = substituted.requirement.trimmedDescription
        let reach = ClauseReader.reach(of: substituted, parameters: generic)
        if reach == .fixedSubject {
            throw UnderstudyError(
                "'\(protocolName)' requires '\(text)' once each associated type a where clause fixes is "
                    + "written as its type, which the spy's where clause can't say; use @GenerateSpies on a "
                    + "class or an actor that conforms to '\(protocolName)' instead",
                at: clause.origin
            )
        }
        return reach == .constrains ? text : nil
    }

    /// `node`, `written` in the protocol, such as "a where clause", with each `Self.Item` written
    /// `Item`, since the spy's generic parameter has the associated type's name. Refuses `Self`
    /// anywhere else in it.
    private static func withoutSelf<Node: SyntaxProtocol>(
        _ node: Node,
        in protocolName: String,
        written: String
    ) throws -> Node {
        let rewritten = SelfMemberRewriter().rewrite(node).cast(Node.self)
        if rewritten.tokens(viewMode: .sourceAccurate).contains(where: { token in token.tokenKind == .keyword(.Self) })
        {
            throw UnderstudyError(
                "'\(protocolName)' has \(written) that names 'Self', which its spy can't keep; use "
                    + "@GenerateSpies on a class or an actor that conforms to '\(protocolName)' instead",
                at: node
            )
        }
        return rewritten
    }

    /// These generics with `extra` added to the spy's `where` clause, leaving out any it already
    /// has.
    func requiring(_ extra: [String]) -> Self {
        // `var` because the copy gains the requirements this one lacks.
        var required = self
        required.requirements += extra.filter { requirement in !requirements.contains(requirement) }
        return required
    }

    /// A `typealias` for each fixed associated type, written with `prefix`, the access level and
    /// a space, so it is as visible as the requirement it meets.
    func aliasDeclarations(prefix: String) -> [DeclSyntax] {
        aliases.map { alias in "\(raw: prefix)typealias \(raw: alias.name) = \(raw: alias.type)" }
    }

    /// Refuses a requirement in `clauses` that, with the others, fixes a generic parameter of the
    /// spy to one type or to another parameter, such as `[Item] == [Int]`, which the compiler
    /// refuses in the Swift 6 language mode.
    private func checkSameTypes(of clauses: [Clause], reader: ClauseReader, in protocolName: String) throws {
        let written = clauses.map { clause in
            Clause(origin: clause.origin, requirement: reader.substituted(clause.requirement))
        }
        let named = parameters.map { parameter in (parameter.name, parameter.constraints) }
        let constraints = Dictionary(uniqueKeysWithValues: named)
        guard let refused = SameTypeGroups.refused(in: written, requirement: \.requirement, parameters: constraints)
        else {
            return
        }
        throw UnderstudyError(
            "'\(protocolName)' requires '\(refused.requirement.requirement.trimmedDescription)', which with its "
                + "other clauses can fix an associated type the spy keeps generic, and a generic parameter fixed "
                + "to one type is an error; use @GenerateSpies on a class or an actor that conforms to "
                + "'\(protocolName)' instead",
            at: refused.origin
        )
    }
}

/// Rewrites `Self.Item` as `Item`, and `Self.Item.Element` as `Item.Element`.
private final class SelfMemberRewriter: SyntaxRewriter {
    override func visit(_ node: MemberTypeSyntax) -> TypeSyntax {
        let visited = super.visit(node)
        guard let member = visited.as(MemberTypeSyntax.self),
            let base = member.baseType.as(IdentifierTypeSyntax.self),
            base.name.tokenKind == .keyword(.Self), base.genericArgumentClause == nil
        else {
            return visited
        }
        let name = TokenSyntax.identifier(member.name.text)
        return TypeSyntax(
            IdentifierTypeSyntax(name: name, genericArgumentClause: member.genericArgumentClause)
                .with(\.leadingTrivia, member.leadingTrivia)
                .with(\.trailingTrivia, member.trailingTrivia)
        )
    }
}

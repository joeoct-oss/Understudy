//
//  SpyGenerics.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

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

    /// The generics of a protocol with no associated types: none.
    static let none = Self()

    /// Whether the protocol declares associated types, whether or not they stay generic.
    let hasAssociatedTypes: Bool
    /// The spy's generic parameters, in the order the protocol declares its associated types.
    let parameters: [Parameter]
    /// The associated types a clause fixes, in the order the protocol declares them.
    let aliases: [Alias]
    /// The requirements of the spy's `where` clause, such as `Page.Element == Post`.
    let requirements: [String]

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
    /// with `Sendable` added to each generic parameter when `isSendable`. A protocol `where` clause
    /// with no associated types next to it is left out, as before. Refuses a clause that names
    /// `Self`, since the spy can't promise a conformance it doesn't write.
    init(of declaration: ProtocolDeclSyntax, isSendable: Bool) throws {
        let declared = declaration.memberBlock.members.compactMap { member in
            member.decl.as(AssociatedTypeDeclSyntax.self)
        }
        guard !declared.isEmpty else {
            self = .none
            return
        }
        let clauses = [declaration.genericWhereClause] + declared.map(\.genericWhereClause)
        let written = try clauses.compactMap(\.self).flatMap(\.requirements).map { requirement in
            try Self.withoutSelf(requirement, in: declaration.name.text, written: "a where clause")
        }
        let (reader, kept) = ClauseReader.read(written, names: declared.map(\.name.text))
        let fixed = reader.fixed
        aliases = declared.compactMap { associated in
            fixed[associated.name.text].map { type in Alias(name: associated.name.text, type: type.trimmedDescription) }
        }
        let generic = Set(declared.map(\.name.text)).subtracting(fixed.keys)
        parameters = try declared.filter { associated in generic.contains(associated.name.text) }.map { associated in
            try Self.parameter(for: associated, reader: reader, in: declaration.name.text, isSendable: isSendable)
        }
        requirements = kept.map { requirement in reader.substituted(requirement) }
            .filter { requirement in ClauseReader.constrains(requirement, anyOf: generic) }
            .map { requirement in requirement.requirement.trimmedDescription }
        hasAssociatedTypes = true
    }

    /// The generics of a protocol with no associated types.
    private init() {
        hasAssociatedTypes = false
        parameters = []
        aliases = []
        requirements = []
    }

    /// The generic parameter for an associated type, with its inherited constraints written for
    /// the spy, and `Sendable` when `isSendable` and it isn't marked so already.
    private static func parameter(
        for associated: AssociatedTypeDeclSyntax,
        reader: ClauseReader,
        in protocolName: String,
        isSendable: Bool
    ) throws -> Parameter {
        // `var` because `Sendable` joins the written constraints for a `Sendable` protocol.
        var constraints = try (associated.inheritanceClause?.inheritedTypes ?? []).map { inherited in
            try reader.substituted(withoutSelf(inherited.type, in: protocolName, written: "a constraint"))
                .trimmedDescription
        }
        let isMarkedSendable = constraints.contains { constraint in
            constraint == "Sendable" || constraint == "Swift.Sendable"
        }
        if isSendable, !isMarkedSendable {
            constraints.append(GeneratedName.sendable)
        }
        return Parameter(name: associated.name.text, constraints: constraints)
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

    /// A `typealias` for each fixed associated type, written with `prefix`, the access level and
    /// a space, so it is as visible as the requirement it meets.
    func aliasDeclarations(prefix: String) -> [DeclSyntax] {
        aliases.map { alias in "\(raw: prefix)typealias \(raw: alias.name) = \(raw: alias.type)" }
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

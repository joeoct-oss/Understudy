//
//  ProtocolSpy.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// A protocol `@GenerateSpies` writes a spy for, read from its declaration: its requirements, the
/// protocols it inherits and its associated types.
///
/// Next to every protocol it can forward, the macro also writes `<Name>SpyForwarding` and an
/// extension of the protocol for the types that adopt it. The spy of a protocol that inherits
/// this one stores this one's spy and adopts the forwarding protocol, so the extension answers
/// this one's requirements through that spy.
struct ProtocolSpy {
    /// A protocol this one inherits, whose spy the child's spy stores and forwards to.
    struct Parent {
        /// The parent as written, such as `Base`.
        let type: String
        /// The child spy's initializer label for the parent's spy, such as `base`.
        let label: String

        /// The parent's spy class.
        var spyType: String {
            type + spySuffix
        }

        /// The protocol that lets a child's spy forward to the parent's spy.
        var forwarding: String {
            forwardingName(of: type)
        }

        /// The child spy's stored property that holds the parent's spy, such as `baseSpy`.
        var property: String {
            label + spySuffix
        }
    }

    /// The protocols a spy class can adopt with nothing to forward: markers with no
    /// requirements, and `Actor`, which makes the spy an actor.
    private static let markers: Set = ["Sendable", "Swift.Sendable", "AnyObject", "Actor", "_Concurrency.Actor"]

    /// Standard library protocols a spy satisfies by itself, with nothing to forward: a class or
    /// an actor is `Identifiable` by its object identity, and an `id` the protocol declares is
    /// spied like any other property.
    private static let standardParents: Set = ["Identifiable", "Swift.Identifiable"]

    /// Standard library and Foundation protocols, which have no `@GenerateSpies` to forward to.
    private static let foreignParents: Set = [
        "Equatable", "Hashable", "Comparable", "Codable", "Encodable", "Decodable",
        "CustomStringConvertible", "CustomDebugStringConvertible", "Error", "LocalizedError",
        "Sequence", "Collection", "AsyncSequence", "RawRepresentable", "CaseIterable", "ObservableObject",
    ]

    /// The protocol as written.
    let declaration: ProtocolDeclSyntax
    /// Whether the protocol is declared inside another type, where an extension written at the
    /// top of the file can't see the types its requirements name.
    let isNested: Bool
    /// The protocol's access level, such as `public`; empty for the default.
    let access: String
    /// Whether the protocol inherits `Actor`, so its spy is an actor.
    let isActor: Bool
    /// Whether the protocol inherits `Sendable`.
    let isSendable: Bool
    /// Whether the protocol inherits `Identifiable`, whose `id` is read off any isolation.
    let isIdentifiable: Bool
    /// The protocols it inherits that have requirements, whose spies its spy stores.
    let parents: [Parent]
    /// What the protocol's associated types become in the spy: generic parameters, a `where`
    /// clause and a `typealias` for each one a clause fixes to one type.
    let generics: SpyGenerics
    /// The requirements the protocol declares itself, each of which gets a spy.
    let requirements: [any Requirement]
    /// The name of each requirement's spy, in the order of `requirements`.
    let spyNames: [String]

    /// The protocol's name.
    var name: String {
        declaration.name.text
    }

    /// The spy class's name.
    var spyName: String {
        name + spySuffix
    }

    /// The access level the generated code is written with, followed by a space when there is one.
    var prefix: String {
        access.isEmpty ? "" : access + " "
    }

    /// The protocol's global actor attributes, such as `@MainActor`, one per line.
    var actors: String {
        declaration.attributes.globalActors
            .map { actor in actor.trimmedDescription + "\n" }
            .joined()
    }

    /// This protocol as a parent: the spy that a child's spy stores for it.
    var own: Parent {
        Parent(type: name, label: Self.initializerLabel(for: name))
    }

    /// The name of the spy of the `id` an `Identifiable` protocol declares on an actor or under a
    /// global actor; `nil` for any other protocol. `Identifiable` reads its `id` off any actor, so
    /// that `id` and its spies are `nonisolated`.
    var nonisolatedIdentity: String? {
        guard isIdentifiable, isActor || !actors.isEmpty else {
            return nil
        }
        return zip(requirements, spyNames).first { requirement, _ in
            requirement is PropertyRequirement && !requirement.isStatic && requirement.baseName == "id"
        }?.1
    }

    /// Why this protocol's requirements can't be forwarded to its spy; `nil` when they can.
    var whyNotForwarded: String? {
        if isActor {
            return "is an actor protocol"
        }
        if isNested {
            return "is declared inside another type"
        }
        if nonisolatedIdentity != nil {
            return "declares the 'id' of 'Identifiable' under a global actor"
        }
        if requirements.contains(where: { requirement in requirement is InitializerRequirement }) {
            return "declares an init"
        }
        return generics.hasAssociatedTypes ? "has associated types" : nil
    }

    /// Reads a protocol, or explains why its spy can't be written.
    init(_ declaration: ProtocolDeclSyntax, isNested: Bool) throws {
        self.declaration = declaration
        self.isNested = isNested
        access = GenerateSpiesMacro.access(of: declaration.modifiers)
        let inherited = declaration.inheritanceClause?.inheritedTypes.map(\.type) ?? []
        let written = inherited.map(\.trimmedDescription)
        isActor = written.contains { parent in parent == "Actor" || parent == "_Concurrency.Actor" }
        isSendable = written.contains { parent in parent == "Sendable" || parent == "Swift.Sendable" }
        isIdentifiable = written.contains { parent in parent == "Identifiable" || parent == "Swift.Identifiable" }
        parents = try Self.parents(of: declaration, among: inherited, isActor: isActor)
        let identityType = Self.identityType(in: declaration)
        // A parent the spy forwards to may declare the `id`, which the macro can't see.
        if isIdentifiable, identityType == nil, parents.isEmpty {
            try Self.refuseIdentityConstraint(in: declaration)
        }
        // An actor is Sendable, so its spy's nonisolated spies need Sendable values too. Under a
        // global actor, the nonisolated spy of an `Identifiable` protocol's `id` does as well.
        let identityParameters = isIdentifiable ? Self.sendableIdentityTypes(of: declaration, identityType) : []
        generics = try SpyGenerics(
            of: declaration,
            isSendable: isSendable || isActor,
            sendableParameters: identityParameters,
            // `Identifiable` asks `ID` to be `Hashable`, which a redeclared `ID` keeps on the spy.
            hashableParameters: isIdentifiable ? ["ID"] : []
        )
        let declared = try declaration.memberBlock.members.compactMap { member in
            try Self.requirement(member.decl, in: declaration)
        }
        let names = try UnderstudyMacros.spyNames(for: declared)
        requirements = try Self.settingInitializers(
            of: declared,
            named: names,
            in: declaration,
            isActor: isActor,
            parents: parents
        )
        spyNames = names
        if generics.hasAssociatedTypes, let shared = requirements.first(where: \.isStatic) {
            throw UnderstudyError(
                "'\(shared.baseName)' is static, and a spy with associated types is generic, so it can't "
                    + "keep a static spy; use @GenerateSpies on a class or an actor that conforms to "
                    + "'\(declaration.name.text)' instead",
                at: shared.nameToken
            )
        }
    }

    /// The protocols `declaration` inherits that have requirements, each with the label its spy
    /// takes in the child spy's initializer. Refuses the ones the macro can't forward to.
    private static func parents(
        of declaration: ProtocolDeclSyntax,
        among inherited: [TypeSyntax],
        isActor: Bool
    ) throws -> [Parent] {
        let name = declaration.name.text
        let classForm = "use @GenerateSpies on a class or an actor that conforms to '\(name)' instead"
        let forwarded = inherited.filter { parent in
            let written = parent.trimmedDescription
            return !markers.contains(written) && !standardParents.contains(written)
        }
        return try forwarded.map { parent in
            let written = parent.trimmedDescription
            if isActor {
                throw UnderstudyError(
                    "'\(name)' is an actor protocol that inherits '\(written)', which its spy can't "
                        + "forward to across the actor; \(classForm)",
                    at: parent
                )
            }
            if foreignParents.contains(written) || written.hasPrefix("Swift.") || written.hasPrefix("Foundation.") {
                throw UnderstudyError(
                    "'\(name)' inherits '\(written)', which has no spy to forward to; \(classForm)",
                    at: parent
                )
            }
            if written.contains("<") {
                throw UnderstudyError(
                    "'\(name)' inherits '\(written)', which has associated types, so its spy can't "
                        + "forward to that one's spy; \(classForm)",
                    at: parent
                )
            }
            return Parent(type: written, label: initializerLabel(for: written))
        }
    }

    /// The type of the instance property named `id` that `declaration` declares; `nil` when it
    /// declares none.
    private static func identityType(in declaration: ProtocolDeclSyntax) -> TypeSyntax? {
        let properties = declaration.memberBlock.members.compactMap { member in
            member.decl.as(VariableDeclSyntax.self)
        }
        let instanceProperties = properties.filter { property in
            !property.modifiers.contains { modifier in modifier.name.text == "static" }
        }
        let bindings = instanceProperties.flatMap(\.bindings)
        let identity = bindings.first { binding in
            binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == "id"
        }
        return identity?.typeAnnotation?.type
    }

    /// The associated types of a global actor `declaration` that its `id`'s type, `identityType`,
    /// names, which its spy keeps `Sendable` for the `nonisolated` spy of `id`, and only those.
    /// Empty with no global actor, where that spy keeps its isolation, or with no `id`.
    private static func sendableIdentityTypes(
        of declaration: ProtocolDeclSyntax,
        _ identityType: TypeSyntax?
    ) -> Set<String> {
        guard declaration.attributes.hasGlobalActor, let identityType else {
            return []
        }
        let associated = declaration.memberBlock.members.compactMap { member in
            member.decl.as(AssociatedTypeDeclSyntax.self)?.name.text
        }
        let named = identityType.unqualifiedNames
        return Set(associated).intersection(named)
    }

    /// Refuses an `Identifiable` protocol with no `id` and no parent spy that names its own `ID`,
    /// the associated type of `Identifiable`: in an associated type of that name, or in a `where`
    /// clause, on the protocol or on an associated type. Its spy's `id` would be the
    /// `ObjectIdentifier` Swift gives a class, which such a constraint can rule out.
    private static func refuseIdentityConstraint(in declaration: ProtocolDeclSyntax) throws {
        // An associated type's default isn't a constraint, so only its inheritance and `where`
        // clauses count. Redeclaring `ID` itself, even bare or with a default, makes it the spy's
        // generic parameter, which an `ObjectIdentifier` can't be.
        let associatedTypes = declaration.memberBlock.members.compactMap { member in
            member.decl.as(AssociatedTypeDeclSyntax.self)
        }
        let constrainedType = associatedTypes.first { associated in
            if associated.name.text == "ID" {
                return true
            }
            let clauses = [
                associated.inheritanceClause.map(Syntax.init),
                associated.genericWhereClause.map(Syntax.init),
            ]
            .compactMap { clause in clause }
            return clauses.contains { clause in clause.unqualifiedNames.contains("ID") }
        }
        let protocolConstraint = declaration.genericWhereClause.flatMap { clause in
            clause.unqualifiedNames.contains("ID") ? Syntax(clause) : nil
        }
        guard let constraint = protocolConstraint ?? constrainedType.map(Syntax.init) else {
            return
        }
        let name = declaration.name.text
        throw UnderstudyError(
            "'\(name)' constrains the 'ID' of 'Identifiable' but declares no 'id', so its spy's 'id' would "
                + "be its ObjectIdentifier; declare 'var id: ID { get }' in '\(name)'",
            at: constraint
        )
    }

    /// The label a parent's spy takes in the child spy's initializer: the parent's name with its
    /// leading capitals in lower case, as Swift names a value of a type, such as `base` for
    /// `Base`, `urlLoader` for `URLLoader` and `accountBase` for `Account.Base`.
    private static func initializerLabel(for parent: String) -> String {
        let name = parent.split(separator: ".").map(String.init).joined()
        let capitals = name.prefix { character in character.isUppercase }
        let lowered = capitals.count > 1 && capitals.count < name.count ? capitals.dropLast() : capitals
        return lowered.lowercased() + name.dropFirst(lowered.count)
    }

    /// The requirement a member declares; `nil` for an associated type, which `SpyGenerics`
    /// reads instead.
    private static func requirement(
        _ member: DeclSyntax,
        in declaration: ProtocolDeclSyntax
    ) throws -> (any Requirement)? {
        if let function = member.as(FunctionDeclSyntax.self) {
            return try FunctionRequirement(function)
        }
        if let property = member.as(VariableDeclSyntax.self) {
            return try PropertyRequirement(property, inProtocol: true)
        }
        if let spied = member.as(SubscriptDeclSyntax.self) {
            return try SubscriptRequirement(spied, inProtocol: true)
        }
        if let initializer = member.as(InitializerDeclSyntax.self) {
            return try InitializerRequirement(initializer)
        }
        if member.is(AssociatedTypeDeclSyntax.self) {
            return nil
        }
        throw UnderstudyError(
            "'\(declaration.name.text)' has a requirement that is not a function, a property, a "
                + "subscript or an init; write its double by hand, or use @GenerateSpies on a class or an actor",
            at: member
        )
    }

    /// The requirement with a body that calls `spy`, for the spy class and the forwarding
    /// extension: `nonisolated` when it is the `id` of `nonisolatedIdentity`.
    func implementation(of requirement: any Requirement, spy: String) -> DeclSyntax {
        let written = requirement.implementation(spy: spy, access: access)
        guard spy == nonisolatedIdentity, var property = written.as(VariableDeclSyntax.self) else {
            return written
        }
        property.modifiers.append(DeclModifierSyntax(name: .keyword(.nonisolated), trailingTrivia: .space))
        return DeclSyntax(property)
    }
}

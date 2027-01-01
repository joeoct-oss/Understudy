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

        /// The parent's spy class, without the backticks of an escaped name, since `` `Store`Spy ``
        /// is not one name. A module written before it keeps its backticks, as in
        /// `` `repeat`.StoreSpy ``.
        var spyType: String {
            unescapingLastName(of: type) + spySuffix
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
    /// spied like any other property; `Equatable` and `Hashable` compare and hash that identity.
    private static let standardParents: Set = [
        "Identifiable", "Swift.Identifiable", "Equatable", "Swift.Equatable", "Hashable", "Swift.Hashable",
    ]

    /// Standard library and Foundation protocols, which have no `@GenerateSpies` to forward to.
    private static let foreignParents: Set = [
        "Comparable", "Codable", "Encodable", "Decodable",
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
    /// Whether the protocol inherits `Equatable`, or `Hashable`, which inherits it, so its spy
    /// writes `==`.
    let isEquatable: Bool
    /// Whether the protocol inherits `Hashable`, so its spy writes `hash(into:)`.
    let isHashable: Bool
    /// The protocols it inherits that have requirements, whose spies its spy stores.
    let parents: [Parent]
    /// What the protocol's associated types become in the spy: generic parameters, a `where`
    /// clause and a `typealias` for each one a clause fixes to one type.
    let generics: SpyGenerics
    /// The requirements the protocol declares itself, each of which gets a spy.
    let requirements: [any Requirement]
    /// The name of each requirement's spy, in the order of `requirements`.
    let spyNames: [String]
    /// The names of the spies whose unscripted calls can go to a working fake; empty when the
    /// protocol's spy can't stand in front of one.
    let forwardedSpies: Set<String>
    /// The names of the static spies whose unscripted calls can go to a working type. Apart from
    /// ``forwardedSpies``, which decide whether the spy has an `init(forwardingTo:)`.
    let forwardedStatics: Set<String>

    /// The protocol's name.
    var name: String {
        declaration.name.text
    }

    /// The spy class's name, without the backticks of an escaped protocol name, so
    /// `` protocol `Dock` `` gets `DockSpy`.
    var spyName: String {
        FunctionRequirement.unescaped(name) + spySuffix
    }

    /// The access level the generated code is written with, followed by a space when there is one.
    var prefix: String {
        access.isEmpty ? "" : access + " "
    }

    /// The protocol's `@available` attributes, one per line, which every declaration written
    /// for it repeats, since each one names the protocol. One under an `#if` keeps its `#if`.
    var availability: String {
        declaration.attributes.availability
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
        if generics.hasAssociatedTypes {
            return "has associated types"
        }
        if let offActor = synchronousRequirementOffTheActor {
            return "declares '\(offActor.baseName)' off its own global actor"
        }
        return requirementNamingIdentity.map { requirement in
            "names the 'ID' of 'Identifiable' in '\(requirement.baseName)'"
        }
    }

    /// Reads a protocol, or explains why its spy can't be written.
    init(_ declaration: ProtocolDeclSyntax, isNested: Bool) throws {
        self.declaration = declaration
        self.isNested = isNested
        access = GenerateSpiesMacro.access(of: declaration.modifiers)
        let inherited = declaration.inheritanceClause?.inheritedTypes.map(\.type) ?? []
        isActor = declaration.inherits("Actor", of: "_Concurrency")
        isSendable = declaration.inherits("Sendable")
        isIdentifiable = declaration.inherits("Identifiable")
        isHashable = declaration.inherits("Hashable")
        isEquatable = isHashable || declaration.inherits("Equatable")
        parents = try Self.parents(of: declaration, among: inherited, isActor: isActor)
        let identityType = Self.identityType(in: declaration)
        // A parent the spy forwards to may declare the `id`, which the macro can't see.
        if isIdentifiable, identityType == nil, parents.isEmpty {
            try Self.refuseIdentityConstraint(in: declaration)
        }
        generics = try Self.generics(
            of: declaration,
            isSendable: isSendable || isActor,
            isIdentifiable: isIdentifiable,
            identityType: identityType
        )
        let declared = try declaration.memberBlock.members.compactMap { [isEquatable, isHashable] member in
            Self.restatesIdentityMember(member.decl, isEquatable: isEquatable, isHashable: isHashable)
                ? nil : try Self.requirement(member.decl, in: declaration)
        }
        let names = try UnderstudySpyWriting.spyNames(for: declared)
        requirements = try Self.settingInitializers(
            of: declared,
            named: names,
            in: declaration,
            isActor: isActor,
            parents: parents
        )
        spyNames = names
        let named = zip(requirements, names)
        forwardedSpies = Self.forwardedSpies(of: declaration, among: named, parents: parents, generics: generics)
        forwardedStatics = Self.forwardedStatics(of: declaration, among: named, parents: parents, generics: generics)
        try Self.refuseStaticSpy(among: requirements, of: declaration, isGeneric: generics.hasAssociatedTypes)
    }

    /// Refuses a static requirement next to an associated type: the spy is then generic, and a
    /// generic class can't keep a static spy.
    private static func refuseStaticSpy(
        among requirements: [any Requirement],
        of declaration: ProtocolDeclSyntax,
        isGeneric: Bool
    ) throws {
        guard isGeneric, let shared = requirements.first(where: \.isStatic) else {
            return
        }
        throw UnderstudyError(
            "'\(shared.baseName)' is static, and a spy with associated types is generic, so it can't "
                + "keep a static spy; use @GenerateSpies on a class or an actor that conforms to "
                + "'\(declaration.name.text)' instead",
            at: shared.nameToken
        )
    }

    /// The protocols `declaration` inherits that have requirements, each with the label its spy
    /// takes in the child spy's initializer. Refuses the ones the macro can't forward to, and two
    /// whose spies share a label, such as `Store` and `Depot.Store`, since their forwarding
    /// protocols ask for spies of different types under the same name.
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
        // `var` because each parent adds its label, so a later one with the same label is caught.
        var labelled: [String: String] = [:]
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
            let label = initializerLabel(for: written)
            if let earlier = labelled[label] {
                throw UnderstudyError(
                    "'\(name)' inherits '\(earlier)' and '\(written)', whose spies both go by '\(label)Spy', so "
                        + "its spy can't forward to both; \(classForm)",
                    at: parent
                )
            }
            labelled[label] = written
            return Parent(type: written, label: label)
        }
    }

    /// The label a parent's spy takes in the child spy's initializer: the parent's own name with
    /// its leading capitals in lower case, as Swift names a value of a type, such as `base` for
    /// `Base`, `urlLoader` for `URLLoader` and `base` for `Account.Base` too, since the parent's
    /// forwarding protocol asks for its spy by its own name, wherever it is declared.
    private static func initializerLabel(for parent: String) -> String {
        let name = FunctionRequirement.unescaped(parent).split(separator: ".").last.map(String.init) ?? parent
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
    /// extension. A property is `nonisolated` when it is the `id` of `nonisolatedIdentity`, or when
    /// an actor protocol declares it so, for callers that don't wait. One with an `async` get
    /// doesn't take the word: its callers wait, and `await` would warn on a `nonisolated` copy. A
    /// static one is off the actor without it. `holder` is what may hold a working fake: `self`, or
    /// a child's stored spy of this protocol, whose class holds the type a static requirement goes
    /// to.
    func implementation(of requirement: any Requirement, spy: String, holder: String = "self") -> DeclSyntax {
        let fake = requirement.isStatic ? typeReach(for: spy, holder: holder) : reach(for: spy, holder: holder)
        let written = requirement.implementation(spy: spy, access: access, fake: fake)
        let declared = requirement as? PropertyRequirement
        let isReadWithoutWaiting = declared?.isNonisolated == true && declared?.isAsync == false
        let staysOffActor = isActor && isReadWithoutWaiting && !requirement.isStatic
        guard spy == nonisolatedIdentity || staysOffActor, var property = written.as(VariableDeclSyntax.self) else {
            return written
        }
        property.modifiers.append(DeclModifierSyntax(name: .keyword(.nonisolated), trailingTrivia: .space))
        return DeclSyntax(property)
    }
}

extension ProtocolDeclSyntax {
    /// Whether it names the protocol `name` of `module` among those it inherits, with or without
    /// the module.
    func inherits(_ name: String, of module: String = "Swift") -> Bool {
        let written = inheritanceClause?.inheritedTypes.map(\.type.trimmedDescription) ?? []
        return written.contains(name) || written.contains("\(module).\(name)")
    }
}

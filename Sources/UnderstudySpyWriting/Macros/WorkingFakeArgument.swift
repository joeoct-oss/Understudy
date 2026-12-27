//
//  WorkingFakeArgument.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxMacros

/// The argument of `@GenerateSpies(forwardingTo: (any Store).self)` on a class or an actor: the
/// protocol whose working fake the double's spies stand in front of. `@GenerateSpies`, `@Spied` and
/// `@SpiedProperty` each read it from the same attribute, so they agree on what goes to the fake.
struct WorkingFakeArgument {
    /// What the fake conforms to, such as `Store` or `Repository<Item>`.
    let constraint: String
    /// What the double runs on: its own actor, or a global one, where its fake lives too.
    private let isolation: DoubleIsolation

    /// Whether it names a protocol's associated types.
    private var namesAssociatedTypes: Bool {
        constraint.contains("<")
    }

    /// The protocol an actor's fake conforms to, `nil` for a class. `Sendable` too, since the code
    /// of another actor uses it, except beside associated types, where Swift 6.0 and 6.1 take
    /// nothing else: such a protocol is an actor's or `Sendable` itself.
    private var actorProtocol: String? {
        guard isolation == .ownActor else {
            return nil
        }
        return namesAssociatedTypes ? constraint : "\(constraint) & \(GeneratedName.sendable)"
    }

    /// Reads the argument of a double's `@GenerateSpies`; `nil` when it has none. Refuses anything
    /// but `any` of a protocol, since the fake's own type says nothing of what it conforms to.
    init?(of attribute: AttributeSyntax, on attributes: AttributeListSyntax, isActor: Bool) throws {
        guard let argument = attribute.arguments?.as(LabeledExprListSyntax.self)?.first else {
            return nil
        }
        let written = argument.expression.as(MemberAccessExprSyntax.self)?.base?.trimmedDescription ?? ""
        let type = written.trimmingParentheses
        let keyword = "any "
        guard type.hasPrefix(keyword) else {
            throw UnderstudyError(
                "name the protocol the fake conforms to, such as forwardingTo: (any Store).self",
                at: argument.expression
            )
        }
        constraint = String(type.dropFirst(keyword.count))
        isolation = DoubleIsolation(isActor: isActor, attributes: attributes)
    }

    /// The argument of the class or actor around a `@Spied` or a `@SpiedProperty` member; `nil`
    /// when it has none, or one `@GenerateSpies` refuses.
    static func enclosing(_ context: some MacroExpansionContext) -> Self? {
        let type = context.lexicalContext.first
        let actor = type?.as(ActorDeclSyntax.self)
        let attributes = actor?.attributes ?? type?.as(ClassDeclSyntax.self)?.attributes ?? []
        let marked = attributes.lazy.compactMap { element in element.as(AttributeSyntax.self) }
            .first { attribute in
                ["GenerateSpies", "Understudy.GenerateSpies"].contains(attribute.attributeName.trimmedDescription)
            }
        return marked.flatMap { attribute in try? Self(of: attribute, on: attributes, isActor: actor != nil) }
    }

    /// The `unownedExecutor` a double's `block` declares, if it does.
    private static func executor(in block: MemberBlockSyntax) -> PatternSyntax? {
        block.members.lazy.compactMap { member in member.decl.as(VariableDeclSyntax.self) }
            .flatMap(\.bindings).map(\.pattern)
            .first { pattern in FunctionRequirement.unescaped(pattern.trimmedDescription) == "unownedExecutor" }
    }

    /// Whether an unscripted call of `requirement` goes to the fake. A property of a protocol with
    /// associated types doesn't: Swift crashes on the key path its set would need. Neither does
    /// one of an actor, which Swift gives no key path at all, or a static one: Swift crashes on a
    /// key path to it. A static function goes to the working type.
    func gets(_ requirement: any SpiedMember) -> Bool {
        guard !requirement.isStatic else {
            return !(requirement is PropertyRequirement) && requirement.isForwardable(from: isolation.ofStatics)
        }
        let hasKeyPath = isolation != .ownActor && !namesAssociatedTypes
        return requirement.isForwardable(from: isolation) && (hasKeyPath || !(requirement is PropertyRequirement))
    }

    /// How the double's code for `requirement` reaches the fake, or the working type for a static
    /// one; `nil` when neither gets it. A static member is on no actor instance, so nothing goes
    /// around a call.
    func reach(for requirement: any SpiedMember) -> FakeReach? {
        guard gets(requirement) else {
            return nil
        }
        return requirement.isStatic
            ? FakeReach(holder: "self." + GeneratedName.storedFakeType, actorProtocol: nil)
            : FakeReach(holder: "self." + GeneratedName.storedFake, actorProtocol: actorProtocol)
    }

    /// Refuses the argument on a protocol, whose spy takes a fake without being asked.
    func refuseMisplaced(on declaration: some DeclGroupSyntax, at attribute: AttributeSyntax) throws {
        guard declaration.is(ProtocolDeclSyntax.self) else {
            return
        }
        throw UnderstudyError(
            "'forwardingTo' is for a class or an actor; a protocol's spy has 'init(forwardingTo:)' without it",
            at: attribute
        )
    }

    /// How the double keeps the fake, with its requirements and their spies' names; `nil` when
    /// only static ones can be passed on. Refuses a double with none that can, and an actor that
    /// writes in `block` the executor its fake gives it.
    func storage(
        for requirements: [any SpiedMember],
        named names: [String],
        in block: MemberBlockSyntax
    ) throws -> FakeStorage? {
        let instances = zip(requirements, names).filter { requirement, _ in !requirement.isStatic }
        let forwarded = instances.filter { requirement, _ in gets(requirement) }
        guard !forwarded.isEmpty else {
            guard !requirements.contains(where: gets) else {
                return nil
            }
            throw UnderstudyError("none of the spied requirements can go to a working fake; remove 'forwardingTo'")
        }
        let isActor = isolation == .ownActor
        let storage = FakeStorage(
            name: GeneratedName.storedFake,
            protocolType: actorProtocol ?? constraint,
            // Whether the protocol lets a property be set isn't known here, so any may need one. A
            // requirement on the double's own actor has a fake that is an actor already.
            isObject: forwarded.contains { requirement, _ in
                let isSettable = requirement.setSpyType != nil || requirement is PropertyRequirement
                return isSettable && !(isActor && requirement.isOnActor)
            },
            forwarded: forwarded,
            keptSpies: instances.filter { requirement, _ in !gets(requirement) }.map(\.1),
            isPrivate: true,
            isActor: isActor
        )
        if storage.sharesExecutor, let executor = Self.executor(in: block) {
            throw UnderstudyError(
                "the double runs on its fake's executor, so @GenerateSpies writes 'unownedExecutor'; remove this one",
                at: executor
            )
        }
        return storage
    }

    /// How the double keeps the working type its static functions stand in front of, with its
    /// requirements and their spies' names; `nil` when it has none to pass on.
    func typeStorage(for requirements: [any SpiedMember], named names: [String]) -> FakeTypeStorage? {
        let statics = zip(requirements, names).filter { requirement, _ in requirement.isStatic }
        let forwarded = statics.filter { requirement, _ in gets(requirement) }
        guard !forwarded.isEmpty else {
            return nil
        }
        return FakeTypeStorage(
            name: GeneratedName.storedFakeType,
            protocolType: constraint,
            staysOnActor: isolation == .globalActor,
            forwardedSpies: forwarded.map(\.1),
            keptSpies: statics.filter { requirement, _ in !gets(requirement) }.map(\.1),
            isPrivate: true
        )
    }
}

extension String {
    /// The text without the parentheses around it, such as `any Store` for `(any Store)`.
    fileprivate var trimmingParentheses: String {
        hasPrefix("(") && hasSuffix(")") ? String(dropFirst().dropLast()) : self
    }
}

//
//  WorkingFakeArgument.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxMacros

/// The argument of `@GenerateSpies(forwardingTo: (any Store).self)` on a class: the protocol whose
/// working fake the class's spies stand in front of. `@GenerateSpies`, `@Spied` and
/// `@SpiedProperty` each read it from the same attribute, so they agree on what goes to the fake.
struct WorkingFakeArgument {
    /// What the fake conforms to, such as `Store` or `Repository<Item>`.
    let constraint: String
    /// Whether the class has a global actor, so its fake lives there.
    let isGlobalActor: Bool

    /// Reads the argument of a class's `@GenerateSpies`; `nil` when it has none. Refuses anything
    /// but `any` of a protocol, since the fake's own type says nothing of what it conforms to.
    init?(of attribute: AttributeSyntax, on attributes: AttributeListSyntax) throws {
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
        isGlobalActor = attributes.mayHoldGlobalActor
    }

    /// The argument of the class around a `@Spied` or a `@SpiedProperty` member; `nil` when it has
    /// none, or one `@GenerateSpies` refuses.
    static func enclosing(_ context: some MacroExpansionContext) -> Self? {
        guard let attributes = context.lexicalContext.first?.as(ClassDeclSyntax.self)?.attributes else {
            return nil
        }
        let marked = attributes.lazy.compactMap { element in element.as(AttributeSyntax.self) }
            .first { attribute in
                ["GenerateSpies", "Understudy.GenerateSpies"].contains(attribute.attributeName.trimmedDescription)
            }
        return marked.flatMap { attribute in try? Self(of: attribute, on: attributes) }
    }

    /// Whether an unscripted call of `requirement` goes to the fake. A property of a protocol with
    /// associated types doesn't: Swift crashes on the key path its set would need.
    func gets(_ requirement: any SpiedMember) -> Bool {
        let isGeneric = constraint.contains("<")
        return requirement.isForwardable(from: isGlobalActor ? .globalActor : .none)
            && !(isGeneric && requirement is PropertyRequirement)
    }

    /// Refuses the argument on anything but a class: a protocol's spy takes a fake without being
    /// asked, an actor protocol's included.
    func refuseMisplaced(on declaration: some DeclGroupSyntax, at attribute: AttributeSyntax) throws {
        guard !declaration.is(ClassDeclSyntax.self) else {
            return
        }
        let why =
            declaration.is(ProtocolDeclSyntax.self)
            ? "'forwardingTo' is for a class; a protocol's spy has 'init(forwardingTo:)' without it"
            : "'forwardingTo' is for a class; mark the actor's protocol, whose spy has 'init(forwardingTo:)'"
        throw UnderstudyError(why, at: attribute)
    }

    /// How the class keeps the fake, with its requirements and their spies' names. Refuses a class
    /// with no requirement the fake could get.
    func storage(for requirements: [any SpiedMember], named names: [String]) throws -> FakeStorage {
        let instances = zip(requirements, names).filter { requirement, _ in !requirement.isStatic }
        let forwarded = instances.filter { requirement, _ in gets(requirement) }
        guard !forwarded.isEmpty else {
            throw UnderstudyError("none of the spied requirements can go to a working fake; remove 'forwardingTo'")
        }
        return FakeStorage(
            name: GeneratedName.storedFake,
            protocolType: constraint,
            // Whether the protocol lets a property be set isn't known here, so any may need one.
            isObject: forwarded.contains { requirement, _ in
                requirement.setSpyType != nil || requirement is PropertyRequirement
            },
            forwarded: forwarded,
            keptSpies: instances.filter { requirement, _ in !gets(requirement) }.map(\.1),
            isPrivate: true,
            isActor: false
        )
    }
}

extension String {
    /// The text without the parentheses around it, such as `any Store` for `(any Store)`.
    fileprivate var trimmingParentheses: String {
        hasPrefix("(") && hasSuffix(")") ? String(dropFirst().dropLast()) : self
    }
}

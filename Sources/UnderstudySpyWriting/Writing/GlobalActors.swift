//
//  GlobalActors.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension AttributeListSyntax {
    /// The global actor attributes in the list, such as `@MainActor`. The macros see only syntax,
    /// so they know a global actor by its name ending in `Actor`; one with another name isn't
    /// seen as one.
    var globalActors: [AttributeSyntax] {
        compactMap { element in element.as(AttributeSyntax.self) }
            .filter { attribute in attribute.attributeName.trimmedDescription.hasSuffix("Actor") }
    }

    /// Whether the list holds a global actor attribute, such as `@MainActor`.
    var hasGlobalActor: Bool {
        !globalActors.isEmpty
    }

    /// Whether the list may hold a global actor attribute, whatever its name, in a clause of an
    /// `#if` too.
    var mayHoldGlobalActor: Bool {
        contains { element in
            switch element {
            case .attribute(let attribute):
                attribute.mayBeGlobalActor
            case .ifConfigDecl(let block):
                block.mayHoldGlobalActor
            }
        }
    }

    /// The attributes a copy of the declaration needs to call a fake's: its `@available`, and any
    /// that may be a global actor. One per line, each in the `#if` it is in.
    var forCallingAFake: String {
        lines { attribute in attribute.isAvailability || attribute.mayBeGlobalActor }
    }
}

extension ProtocolSpy {
    /// Whether the extension that forwards to the spy may cross from another actor to the
    /// protocol's own, in an `async` requirement that isn't on it. Swift 6 mode lets only a
    /// `Sendable` spy cross.
    var forwardsFromOffTheActor: Bool {
        requirements.contains { requirement in leavesGlobalActor(requirement, isAsync: true) }
    }

    /// The first synchronous requirement off the protocol's global actor; `nil` for none. The
    /// extension that forwards to the spy can't read the spy there: only an `async` one can wait
    /// for the actor.
    var synchronousRequirementOffTheActor: (any Requirement)? {
        requirements.first { requirement in leavesGlobalActor(requirement, isAsync: false) }
    }

    /// Whether the protocol is on a global actor and `requirement` is a function or a subscript off
    /// it, `nonisolated` or on another global actor, that is `async` or not, as `isAsync` says. A
    /// property isn't one of them: its accessors are written on the protocol's own actor.
    private func leavesGlobalActor(_ requirement: any Requirement, isAsync: Bool) -> Bool {
        guard !actors.isEmpty else {
            return false
        }
        switch requirement {
        case let function as FunctionRequirement:
            return function.isAsync == isAsync && leavesGlobalActor(function.declaration)
        case let accessed as SubscriptRequirement:
            return accessed.isAsync == isAsync && leavesGlobalActor(accessed.declaration)
        default:
            return false
        }
    }

    /// Whether `member` is written `nonisolated` or on a global actor other than the protocol's.
    /// Actors are compared by their last name, since `MainActor` may be written
    /// `_Concurrency.MainActor` in one place only.
    private func leavesGlobalActor(_ member: some WithAttributesSyntax & WithModifiersSyntax) -> Bool {
        let own = declaration.attributes.globalActors.map(\.lastName)
        let others = member.attributes.globalActors.map(\.lastName)
        return member.modifiers.contains { modifier in modifier.name.text == "nonisolated" }
            || others.contains { actor in !own.contains(actor) }
    }
}

extension IfConfigDeclSyntax {
    /// Whether a clause of the block may hold a global actor attribute.
    var mayHoldGlobalActor: Bool {
        clauses.contains { clause in
            clause.elements?.as(AttributeListSyntax.self)?.mayHoldGlobalActor == true
        }
    }
}

extension AttributeSyntax {
    /// The attribute's name without the module or the types it is written in.
    fileprivate var lastName: String? {
        attributeName.trimmedDescription.split(separator: ".").last.map(String.init)
    }

    /// Whether the attribute may be a global actor, whatever its name: any that isn't known to be
    /// something else.
    var mayBeGlobalActor: Bool {
        let otherAttributes = [
            "GenerateSpies", "Understudy.GenerateSpies", "Observable", "Observation.Observable", "Spied",
            "Understudy.Spied", "SpiedProperty", "Understudy.SpiedProperty", "_spi", "available",
            "discardableResult", "inlinable", "inline", "nonobjc", "objc", "objcMembers", "preconcurrency",
            "usableFromInline",
        ]
        return !otherAttributes.contains(attributeName.trimmedDescription)
    }
}

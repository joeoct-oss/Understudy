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

extension IfConfigDeclSyntax {
    /// Whether a clause of the block may hold a global actor attribute.
    var mayHoldGlobalActor: Bool {
        clauses.contains { clause in
            clause.elements?.as(AttributeListSyntax.self)?.mayHoldGlobalActor == true
        }
    }
}

extension AttributeSyntax {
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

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

    /// Whether the list may hold a global actor attribute, whatever its name: any attribute that
    /// isn't known to be something else, in a clause of an `#if` too.
    var mayHoldGlobalActor: Bool {
        let otherAttributes = [
            "GenerateSpies", "Understudy.GenerateSpies", "Spied", "Understudy.Spied", "SpiedProperty",
            "Understudy.SpiedProperty", "_spi", "available", "discardableResult", "objc", "preconcurrency",
            "usableFromInline",
        ]
        return contains { element in
            if let block = element.as(IfConfigDeclSyntax.self) {
                return block.clauses.contains { clause in
                    clause.elements?.as(AttributeListSyntax.self)?.mayHoldGlobalActor == true
                }
            }
            let name = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription ?? ""
            return !otherAttributes.contains(name)
        }
    }
}

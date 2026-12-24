//
//  ModuleScan+SPI.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension ModuleScan {
    /// The `@_spi(...)` attribute written on `declaration`, as written; `nil` when it has none.
    /// One under an attribute `#if` counts too: that build's import can't see the protocol either.
    static func spiAttribute(of declaration: ProtocolDeclSyntax) -> String? {
        spiAttribute(in: declaration.attributes)
    }

    /// The first `@_spi(...)` attribute in `attributes`, looking inside every `#if` clause.
    static func spiAttribute(in attributes: AttributeListSyntax) -> String? {
        attributes.lazy.compactMap(spiAttribute(inElement:)).first
    }

    /// `element` as written when it is `@_spi(...)`, or the first one in its `#if` clauses.
    private static func spiAttribute(inElement element: AttributeListSyntax.Element) -> String? {
        if let attribute = element.as(AttributeSyntax.self) {
            return attribute.attributeName.trimmedDescription == "_spi" ? attribute.trimmedDescription : nil
        }
        let clauses = element.as(IfConfigDeclSyntax.self)?.clauses ?? []
        return clauses.lazy
            .compactMap { clause in clause.elements?.as(AttributeListSyntax.self) }
            .compactMap(spiAttribute(in:))
            .first
    }
}

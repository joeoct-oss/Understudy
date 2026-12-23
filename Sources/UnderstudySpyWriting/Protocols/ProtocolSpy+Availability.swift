//
//  ProtocolSpy+Availability.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension ProtocolSpy {
    /// The `@available` attributes in `attributes`, one per line. An `#if` block that holds one,
    /// at any depth, is written with its clauses and only their `@available` attributes, so
    /// `#if os(macOS) @available(macOS 99, *) #endif` stays conditional.
    static func availability(in attributes: AttributeListSyntax) -> String {
        attributes.map { element in
            switch element {
            case .attribute(let attribute):
                availability(of: attribute)
            case .ifConfigDecl(let block):
                availability(in: block)
            }
        }
        .joined()
    }

    /// `attribute` on a line of its own when it is an `@available`, or nothing.
    private static func availability(of attribute: AttributeSyntax) -> String {
        attribute.attributeName.trimmedDescription == "available" ? attribute.trimmedDescription + "\n" : ""
    }

    /// `block` with only its `@available` attributes, or nothing when it holds none.
    private static func availability(in block: IfConfigDeclSyntax) -> String {
        let clauses = block.clauses.map { clause in
            let none: [AttributeListSyntax.Element] = []
            let inner = clause.elements?.as(AttributeListSyntax.self) ?? AttributeListSyntax(none)
            let keyword = [clause.poundKeyword.text, clause.condition?.trimmedDescription]
                .compactMap(\.self)
                .joined(separator: " ")
            return (keyword: keyword, available: availability(in: inner))
        }
        guard clauses.contains(where: { clause in !clause.available.isEmpty }) else {
            return ""
        }
        return clauses.map { clause in clause.keyword + "\n" + clause.available }.joined() + "#endif\n"
    }
}

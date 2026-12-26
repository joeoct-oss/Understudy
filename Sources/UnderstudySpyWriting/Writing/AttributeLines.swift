//
//  AttributeLines.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension AttributeListSyntax {
    /// The `@available` attributes in the list, one per line.
    var availability: String {
        lines(keeping: \.isAvailability)
    }

    /// The attributes `isKept` accepts, one per line. An `#if` block that holds one, at any depth,
    /// is written with its clauses and only those attributes, so
    /// `#if os(macOS) @available(macOS 99, *) #endif` stays conditional.
    func lines(keeping isKept: (AttributeSyntax) -> Bool) -> String {
        map { element in
            switch element {
            case .attribute(let attribute):
                attribute.line(keeping: isKept)
            case .ifConfigDecl(let block):
                block.lines(keeping: isKept)
            }
        }
        .joined()
    }
}

extension IfConfigDeclSyntax {
    /// The block with only the attributes `isKept` accepts, or nothing when it holds none.
    func lines(keeping isKept: (AttributeSyntax) -> Bool) -> String {
        let clauses = clauses.map { clause in
            let none: [AttributeListSyntax.Element] = []
            let inner = clause.elements?.as(AttributeListSyntax.self) ?? AttributeListSyntax(none)
            let keyword = [clause.poundKeyword.text, clause.condition?.trimmedDescription]
                .compactMap(\.self)
                .joined(separator: " ")
            return (keyword: keyword, kept: inner.lines(keeping: isKept))
        }
        guard clauses.contains(where: { clause in !clause.kept.isEmpty }) else {
            return ""
        }
        return clauses.map { clause in clause.keyword + "\n" + clause.kept }.joined() + "#endif\n"
    }
}

extension AttributeSyntax {
    /// Whether the attribute is an `@available`.
    var isAvailability: Bool {
        attributeName.trimmedDescription == "available"
    }

    /// The attribute on a line of its own when `isKept` accepts it, or nothing.
    func line(keeping isKept: (AttributeSyntax) -> Bool) -> String {
        isKept(self) ? trimmedDescription + "\n" : ""
    }
}

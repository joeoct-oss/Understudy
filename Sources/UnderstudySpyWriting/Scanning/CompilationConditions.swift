//
//  CompilationConditions.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// The `#if` conditions a declaration sits under, so its spy, or an import, is written under the
/// same ones: a macOS-only protocol's spy builds only on macOS.
///
/// - `Hashable`: imports under the same conditions are written once.
/// - `Sendable`: part of a scan's result.
struct CompilationConditions: Hashable, Sendable {
    /// No condition: the code is compiled everywhere.
    static let none = Self(clauses: [String]())

    /// One condition per enclosing `#if` clause, outermost first, such as `os(macOS)`, or
    /// `!(os(Linux)) && canImport(UIKit)` for an `#elseif`.
    let clauses: [String]

    /// The condition under which `clause`'s code is compiled: its own condition, after every
    /// earlier clause of its `#if` failed.
    private static func condition(of clause: IfConfigClauseSyntax) -> String {
        let siblings = clause.parent?.as(IfConfigClauseListSyntax.self).map(Array.init) ?? [clause]
        let earlier = siblings.prefix { sibling in sibling.id != clause.id }
            .compactMap(\.condition)
            .map { condition in "!(\(condition.trimmedDescription))" }
        let own = clause.condition.map { condition in grouped(condition.trimmedDescription) }
        return (earlier + [own].compactMap(\.self)).joined(separator: " && ")
    }

    /// `condition` in parentheses when it joins others with `&&` or `||`, so joining it with `&&`
    /// keeps its meaning.
    private static func grouped(_ condition: String) -> String {
        condition.contains("&&") || condition.contains("||") ? "(\(condition))" : condition
    }

    /// These conditions with the clause `clause` of an `#if` inside them.
    func adding(_ clause: IfConfigClauseSyntax) -> Self {
        let added = clauses + [Self.condition(of: clause)]
        return Self(clauses: added)
    }

    /// These conditions without the innermost clause, once the walk leaves it.
    func leavingClause() -> Self {
        let outer = Array(clauses.dropLast())
        return Self(clauses: outer)
    }

    /// `code` under these conditions.
    func wrapping(_ code: String) -> String {
        guard !clauses.isEmpty else {
            return code
        }
        return "#if \(clauses.joined(separator: " && "))\n\(code)\n#endif"
    }
}

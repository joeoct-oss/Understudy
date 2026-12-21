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
            .map { condition in "!(\(text(of: condition)))" }
        let own = clause.condition.map { condition in grouped(text(of: condition)) }
        return (earlier + [own].compactMap(\.self)).joined(separator: " && ")
    }

    /// `condition` with one spelling for one meaning: its tokens with no space between them
    /// but after a comma or colon and around `&&` and `||`, so `A&&B`, `A && B` and
    /// `A /* && B */ && C`'s `A && C` compare as Swift reads them, and a commented-out `B` is
    /// never taken for a condition.
    private static func text(of condition: ExprSyntax) -> String {
        condition.tokens(viewMode: .sourceAccurate).map(spaced).joined()
    }

    /// `token` with the space `text(of:)` puts around it: one on each side of `&&` and `||`,
    /// one after a comma or colon, and none otherwise.
    private static func spaced(_ token: TokenSyntax) -> String {
        let joins = token.text == "&&" || token.text == "||"
        let before = joins ? " " : ""
        let after = joins || token.tokenKind == .comma || token.tokenKind == .colon ? " " : ""
        return before + token.text + after
    }

    /// `condition` in parentheses when it joins others with `&&` or `||`, so joining it with `&&`
    /// keeps its meaning.
    private static func grouped(_ condition: String) -> String {
        condition.contains("&&") || condition.contains("||") ? "(\(condition))" : condition
    }

    /// Every condition that must hold for code under `clauses` to compile, each `&&` of a clause
    /// split out, outer parentheses removed, so `["os(Linux)", "(DEBUG && !TESTING)"]` gives
    /// `os(Linux)`, `DEBUG` and `!TESTING`. A part joined with `||` outside parentheses stays
    /// whole.
    static func conjuncts(of clauses: [String]) -> Set<String> {
        Set(clauses.flatMap(conjuncts(of:)))
    }

    /// The parts of `condition` joined with `&&` outside any parentheses, each without parentheses
    /// that wrap it whole. A condition with `||` outside parentheses, such as `A || B && C`, is one
    /// part: `||` binds looser, so none of its `&&` parts is required on its own.
    private static func conjuncts(of condition: String) -> [String] {
        let whole = String(condition.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        guard !joinsAlternatives(whole[...]) else {
            return [whole]
        }
        let parts = topLevelParts(of: whole)
        guard parts.count == 1 else {
            return parts.flatMap(conjuncts(of:))
        }
        // One pair of parentheses around it all is removed, so `(A && (B || C))` gives `A` and
        // `B || C`; a part such as `!A` or `(A) || (B)` stays whole.
        let inner = whole.dropFirst().dropLast()
        guard whole.hasPrefix("("), whole.hasSuffix(")"), isBalanced(inner) else {
            return [whole]
        }
        return conjuncts(of: String(inner))
    }

    /// Whether `text` has a `||` outside parentheses, which binds looser than `&&`, so
    /// `A || B && C` is one condition and none of its `&&` parts is required on its own.
    private static func joinsAlternatives(_ text: Substring) -> Bool {
        let depths = text.reduce(into: [Int]()) { depths, character in
            let previous = depths.last ?? 0
            depths.append(previous + (character == "(" ? 1 : character == ")" ? -1 : 0))
        }
        return zip(text.indices, depths).contains { index, depth in
            depth == 0 && text[index...].hasPrefix("||")
        }
    }

    /// Whether every `)` in `text` closes a `(` before it, so parentheses around `text` pair
    /// with each other: true for `A && (B || C)`, false for `A) || (B`.
    private static func isBalanced(_ text: Substring) -> Bool {
        let walk = text.reduce(into: (depth: 0, lowest: 0)) { walk, character in
            walk.depth += character == "(" ? 1 : character == ")" ? -1 : 0
            walk.lowest = min(walk.lowest, walk.depth)
        }
        return walk.lowest >= 0 && walk.depth == 0
    }

    /// `condition` cut at each `&&` outside any parentheses.
    private static func topLevelParts(of condition: String) -> [String] {
        // `var` because the walk keeps the depth of parentheses and the part so far.
        var depth = 0
        // `var` because each `&&` outside parentheses ends a part.
        var parts = [""]
        // `var` because the walk drops each character, or `&&`, once it is read.
        var rest = condition[...]
        while let character = rest.first {
            if depth == 0, rest.hasPrefix("&&") {
                parts.append("")
                rest = rest.dropFirst(2)
                continue
            }
            depth += character == "(" ? 1 : character == ")" ? -1 : 0
            parts[parts.count - 1].append(character)
            rest = rest.dropFirst()
        }
        return parts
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

//
//  CompilationConditions+Formula.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

extension CompilationConditions {
    /// One `#if` condition read as Swift reads it: `||` binds looser than `&&`, `!` negates what
    /// follows it, and parentheses group, so `!(A && B)` holds wherever `A` or `B` doesn't. Each
    /// name, such as `FEATURE` or `os(macOS)`, is true or false in a build; `true` and `false`
    /// are the same in every build.
    struct Formula {
        /// The names the condition reads.
        let names: Set<String>
        /// Whether the condition holds in a build where the names given are true and every other
        /// name is false.
        let holds: (Set<String>) -> Bool

        /// The condition `condition`, written as `CompilationConditions` writes conditions.
        init(_ condition: String) {
            let whole = String(
                condition.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed()
            )
            let alternatives = CompilationConditions.topLevelParts(of: whole, cutAt: "||")
            let required = CompilationConditions.topLevelParts(of: whole, cutAt: "&&")
            let inner = whole.dropFirst().dropLast()
            if alternatives.count > 1 {
                self.init(joining: alternatives.map(Formula.init), whereAny: true)
            } else if required.count > 1 {
                self.init(joining: required.map(Formula.init), whereAny: false)
            } else if whole.hasPrefix("!") {
                let negated = Formula(String(whole.dropFirst()))
                self.init(names: negated.names) { trueNames in !negated.holds(trueNames) }
            } else if whole.hasPrefix("("), whole.hasSuffix(")"), CompilationConditions.isBalanced(inner) {
                self.init(String(inner))
            } else if let constant = Bool(whole) {
                let noNames: Set<String> = []
                self.init(names: noNames) { _ in constant }
            } else {
                let name = [whole]
                self.init(names: Set(name)) { trueNames in trueNames.contains(whole) }
            }
        }

        /// A formula of its names and how it holds.
        private init(names: Set<String>, holds: @escaping (Set<String>) -> Bool) {
            self.names = names
            self.holds = holds
        }

        /// `parts` joined: holding where any part does when `whereAny`, otherwise where all do.
        private init(joining parts: [Formula], whereAny: Bool) {
            let names = parts.reduce(into: Set<String>()) { names, part in names.formUnion(part.names) }
            self.init(names: names) { trueNames in
                whereAny
                    ? parts.contains { part in part.holds(trueNames) }
                    : parts.allSatisfy { part in part.holds(trueNames) }
            }
        }
    }

    /// Whether code under `clauses` can never be compiled, such as under `FEATURE && !FEATURE`:
    /// no build makes every clause hold. Past `conditionLimit` names it gives up and answers
    /// `pastLimit`, which the caller picks as its lenient answer.
    static func neverHold(_ clauses: [String], pastLimit: Bool) -> Bool {
        let none: [Set<String>] = []
        return !clauses.isEmpty && alternatives(none, cover: conjuncts(of: clauses), pastLimit: pastLimit)
    }
}

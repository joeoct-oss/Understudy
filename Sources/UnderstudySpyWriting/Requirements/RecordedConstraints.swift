//
//  RecordedConstraints.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// The names of Swift's own protocols that are recorded as they're written, and `Any`: the ones
    /// whose type `& Swift.Copyable` changes on some version of Swift, such as `Equatable` on 6.4,
    /// and the common ones, which another version could add to them. The others, such as
    /// `CustomReflectable`, are the same type with it.
    ///
    /// Swift 6.4's `Iterable` is left out though its type changes: it's new, and a class
    /// of that name is more likely the user's own, which Swift refuses without `& Swift.Copyable`.
    private static let standardProtocols: Set = [
        "Any", "AnyObject", "Sendable", "SendableMetatype", "Copyable", "Escapable", "BitwiseCopyable", "Error",
        "Actor", "Equatable", "Hashable", "Comparable", "Identifiable", "CaseIterable", "RawRepresentable",
        "Codable", "Decodable", "Encodable", "CodingKey",
        "CustomStringConvertible", "CustomDebugStringConvertible", "LosslessStringConvertible", "StringProtocol",
        "AdditiveArithmetic", "Numeric", "SignedNumeric", "Strideable", "BinaryInteger", "FixedWidthInteger",
        "SignedInteger", "UnsignedInteger", "FloatingPoint", "BinaryFloatingPoint",
        "Sequence", "Collection", "BidirectionalCollection", "RandomAccessCollection", "MutableCollection",
        "RangeReplaceableCollection", "IteratorProtocol", "AsyncSequence", "AsyncIteratorProtocol",
        "BorrowingIteratorProtocol", "SetAlgebra", "OptionSet", "ExpressibleByNilLiteral",
    ]

    /// The type a spy records a value constrained to `constraint` as: `any` of it.
    ///
    /// Swift refuses `any Record` when `Record` is a class, and a macro can't tell a class from a
    /// protocol. `any Record & Swift.Copyable` is fine for both: every class is `Copyable`, and so
    /// is every value of a protocol type, so it asks for nothing more. A constraint that can't be a
    /// class alone, such as `Decodable` or `Record & Tagged`, is recorded as it's written.
    static func recordedType(constrainedTo constraint: TypeSyntax) -> String {
        // Swift can read `any (Record) & Swift.Copyable` as an operation on two values, so it's
        // written without the parentheses.
        let constraint = withoutParentheses(constraint)
        return "any \(constraint.trimmedDescription)" + (mayBeClass(constraint) ? " & \(GeneratedName.copyable)" : "")
    }

    /// Whether `constraint` may be a class and nothing more: one name that isn't in
    /// ``standardProtocols``, alone or with `AnyObject`, which adds nothing to a class.
    private static func mayBeClass(_ constraint: TypeSyntax) -> Bool {
        let constraint = withoutParentheses(constraint)
        if let composition = constraint.as(CompositionTypeSyntax.self) {
            let parts = composition.elements.map(\.type)
                .filter { part in !["AnyObject", "Swift . AnyObject"].contains(spelling(of: part)) }
            return parts.count == 1 && parts.allSatisfy(mayBeClass)
        }
        #if compiler(<6.2)
            // Before Swift 6.2, a protocol with its associated types named, such as `Feed<Int>`,
            // can't be in a composition, so a generic class can't be recorded there.
            if constraint.tokens(viewMode: .sourceAccurate).contains(where: { token in token.tokenKind == .leftAngle })
            {
                return false
            }
        #endif
        let member = constraint.as(MemberTypeSyntax.self)
        // `Actor` and the async sequences are declared in `_Concurrency`.
        if let member, !["Swift", "_Concurrency"].contains(spelling(of: member.baseType)) {
            return true
        }
        // Neither for `~Copyable`, which no spy can record.
        let name = member?.name ?? constraint.as(IdentifierTypeSyntax.self)?.name
        return name.map { name in !standardProtocols.contains(unescaped(name.text)) } ?? false
    }

    /// A type's tokens with one space between them, without parentheses around it or backticks in
    /// it: `Swift . Never` for `Swift.Never`, `` (Swift.`Never`) `` or `Swift /* its module */
    /// .Never`. Two types written alike but for these have the same one.
    static func spelling(of type: TypeSyntax) -> String {
        withoutParentheses(type).tokens(viewMode: .sourceAccurate)
            .map { token in unescaped(token.text) }.joined(separator: " ")
    }

    /// Whether `spelling`, a type as ``spelling(of:)`` gives it, is `any Error`, so that a `throws`
    /// of it is a plain one: `Error`, with or without `any` and its module. `any Error & Sendable`
    /// is the same type, since every `Error` is `Sendable`.
    static func isAnyError(_ spelling: String) -> Bool {
        let tokens = spelling.split(separator: " ")
        let names = tokens.first == "any" ? tokens.dropFirst() : tokens[...]
        let parts = Set(names.split(separator: "&").map { part in part.joined(separator: " ") })
        let errors: Set = ["Error", "Swift . Error"]
        let sendables: Set = ["Sendable", "Swift . Sendable"]
        return !parts.isDisjoint(with: errors) && parts.isSubset(of: errors.union(sendables))
    }

    /// A type as written, on one line and without its comments, so that a stop message, a string on
    /// one line, can name it: `Shop.LogError` when a comment and a new line come before the dot.
    static func oneLine(_ type: TypeSyntax) -> String {
        let tokens = Array(type.tokens(viewMode: .sourceAccurate))
        return zip(tokens, tokens.dropFirst()).reduce(tokens.first?.text ?? "") { text, pair in
            let (before, after) = pair
            let isApart = !before.trailingTrivia.isEmpty || !after.leadingTrivia.isEmpty
            // Swift takes no space after a member's dot.
            let isMember = before.tokenKind == .period || after.tokenKind == .period
            return text + (isApart && !isMember ? " " : "") + after.text
        }
    }
}

//
//  RecordedConstraints.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// The names Swift's own modules give protocols, and `Any`, which never name a class.
    private static let standardProtocols: Set = [
        "Any", "AnyObject", "Sendable", "Error", "Actor",
        "Equatable", "Hashable", "Comparable", "Identifiable", "CaseIterable", "RawRepresentable",
        "Codable", "Decodable", "Encodable", "CodingKey",
        "CustomStringConvertible", "CustomDebugStringConvertible", "LosslessStringConvertible", "StringProtocol",
        "AdditiveArithmetic", "Numeric", "SignedNumeric", "Strideable", "BinaryInteger", "FixedWidthInteger",
        "SignedInteger", "UnsignedInteger", "FloatingPoint", "BinaryFloatingPoint",
        "Sequence", "Collection", "BidirectionalCollection", "RandomAccessCollection", "MutableCollection",
        "RangeReplaceableCollection", "IteratorProtocol", "AsyncSequence", "AsyncIteratorProtocol",
        "SetAlgebra", "OptionSet",
    ]

    /// The type a spy records a value constrained to `constraint` as: `any` of it.
    ///
    /// Swift refuses `any Record` when `Record` is a class, and a macro can't tell a class from a
    /// protocol. `any Record & Swift.Copyable` is fine for both: every class is `Copyable`, and so
    /// is every value of a protocol type, so it asks for nothing more. A constraint that can't be a
    /// class alone, such as `Decodable` or `Record & Tagged`, is recorded as it's written.
    static func recordedType(constrainedTo constraint: TypeSyntax) -> String {
        "any \(constraint.trimmedDescription)" + (mayBeClass(constraint) ? " & \(GeneratedName.copyable)" : "")
    }

    /// Whether `constraint` may be a class and nothing more: one name that isn't a protocol of
    /// Swift's own, alone or with `AnyObject`, which adds nothing to a class.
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
        if let member, spelling(of: member.baseType) != "Swift" {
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
}

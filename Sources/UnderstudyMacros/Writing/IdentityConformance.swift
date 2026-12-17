//
//  IdentityConformance.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// The members a spy writes for an `Equatable` or `Hashable` parent: equality and hashing by the
/// spy's identity, which a test means when it compares two doubles.
extension ProtocolSpy {
    /// Whether `member` restates `==` of an `Equatable` protocol or `hash(into:)` of a `Hashable`
    /// one. The spy writes those by identity, so it doesn't spy them as requirements.
    static func restatesIdentityMember(_ member: DeclSyntax, isEquatable: Bool, isHashable: Bool) -> Bool {
        guard let function = member.as(FunctionDeclSyntax.self) else {
            return false
        }
        let labels = function.signature.parameterClause.parameters.map(\.firstName.text)
        switch function.name.text {
        case "==":
            return isEquatable && function.modifiers.contains { modifier in modifier.name.text == "static" }
        case "hash":
            return isHashable && labels.count == 1 && labels.first == "into"
        default:
            return false
        }
    }

    /// `==` for an `Equatable` or `Hashable` protocol, and `hash(into:)` for a `Hashable` one, for
    /// the spy class. A spy equals only itself, so two spies with the same answers are two
    /// doubles, and it hashes that identity. Inside the class its name stands for its own generic
    /// arguments. On an actor or under a global actor both are `nonisolated`: identity needs no
    /// isolation, and the standard library calls them off any actor.
    ///
    /// The forwarding extension doesn't write them: Swift 6.4 doesn't take an `==` that a macro
    /// writes in an extension as the conformance's `==`, so a child protocol names `Equatable` or
    /// `Hashable` itself, and its spy writes them.
    func identityMembers() -> [DeclSyntax] {
        let isolation = isActor || !actors.isEmpty ? "nonisolated " : ""
        let operands = "left: \(spyName), right: \(spyName)"
        // `var` because hashing is added below for a `Hashable` protocol.
        var members: [DeclSyntax] = []
        if isEquatable {
            members.append(
                """
                \(raw: prefix)\(raw: isolation)static func == (\(raw: operands)) -> Swift.Bool {
                left === right
                }
                """
            )
        }
        if isHashable {
            members.append(
                """
                \(raw: prefix)\(raw: isolation)func hash(into hasher: inout Swift.Hasher) {
                hasher.combine(Swift.ObjectIdentifier(self))
                }
                """
            )
        }
        return members
    }
}

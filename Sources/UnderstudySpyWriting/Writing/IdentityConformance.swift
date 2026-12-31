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
    /// How a restated `==` spells its operands, with or without the ownership the standard
    /// library writes.
    private static let selfNames: Set = ["Self", "borrowing Self", "__shared Self"]
    /// How a restated `==` spells its result.
    private static let booleanNames: Set = ["Bool", "Swift.Bool"]
    /// How a restated `hash(into:)` spells its parameter.
    private static let hasherNames: Set = ["inout Hasher", "inout Swift.Hasher"]
    /// How a restated `hash(into:)` spells its result, when it spells one.
    private static let voidNames: Set = ["", "Void", "Swift.Void", "()"]

    /// `Hashable`, named in the spy's own list as belonging to no actor, for a `Hashable` protocol
    /// under a global actor; empty for any other. Where `InferIsolatedConformances` is on, as in
    /// Xcode's Approachable Concurrency, the conformance would go to that actor, because the
    /// `hashValue` the compiler writes does. An `Equatable` one stays off it, since the spy writes
    /// its whole conformance `nonisolated`. Swift 6.0 and 6.1 have neither the feature nor the
    /// spelling.
    var nonisolatedConformances: [String] {
        #if compiler(>=6.2)
            return isHashable && !actors.isEmpty ? ["nonisolated \(GeneratedName.hashable)"] : []
        #else
            return []
        #endif
    }

    /// Whether `member` restates `==` of an `Equatable` protocol or `hash(into:)` of a `Hashable`
    /// one, signature and all. The spy writes those by identity, so it doesn't spy them as
    /// requirements; any other overload of either name stays a requirement.
    static func restatesIdentityMember(_ member: DeclSyntax, isEquatable: Bool, isHashable: Bool) -> Bool {
        guard let function = member.as(FunctionDeclSyntax.self) else {
            return false
        }
        return isEquatable && isEquality(function) || isHashable && isHashing(function)
    }

    /// Whether `function` is `static func == (Self, Self) -> Bool`.
    private static func isEquality(_ function: FunctionDeclSyntax) -> Bool {
        let types = function.signature.parameterClause.parameters.map(\.type.trimmedDescription)
        let returned = function.signature.returnClause?.type.trimmedDescription ?? ""
        let isStatic = function.modifiers.contains { modifier in modifier.name.text == "static" }
        return function.name.text == "==" && isStatic && types.count == 2
            && types.allSatisfy(selfNames.contains) && booleanNames.contains(returned)
    }

    /// Whether `function` is the instance method `func hash(into: inout Hasher)`.
    private static func isHashing(_ function: FunctionDeclSyntax) -> Bool {
        let parameters = function.signature.parameterClause.parameters
        let types = parameters.map(\.type.trimmedDescription)
        let isStatic = function.modifiers.contains { modifier in modifier.name.text == "static" }
        return function.name.text == "hash" && !isStatic && parameters.first?.firstName.text == "into"
            && types.count == 1
            && hasherNames.contains(types.first ?? "")
            && voidNames.contains(function.signature.returnClause?.type.trimmedDescription ?? "")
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

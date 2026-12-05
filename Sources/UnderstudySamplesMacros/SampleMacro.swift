//
//  SampleMacro.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// `@Sample`: writes `static func sample(...)` on a struct, inside `#if DEBUG`, with a default for
/// each parameter and a body that calls the struct's initializer: for a struct without an `init`
/// of its own, one parameter per property the memberwise initializer takes; for one with its own,
/// one per parameter of the `init` it chooses; and beside it `static func samples(_:)`, a list of
/// samples whose ids, whole numbers and strings differ by their place in it. On an enum it writes
/// `static func sample()`, which returns the case marked `@SampleCase`, or else the first case it
/// doesn't skip, with a default for each of its associated values.
public struct SampleMacro: MemberMacro {
    /// The `sample(...)` and `samples(_:)` functions of a struct, or the `sample()` of an enum,
    /// inside `#if DEBUG`.
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        do {
            if let type = declaration.as(EnumDeclSyntax.self) {
                return [try sample(of: type)]
            }
            return [try sample(of: declaration)]
        } catch let error as SampleError {
            // An error about a property is shown at the property, so the editor marks that line.
            context.diagnose(Diagnostic(node: error.node ?? Syntax(node), message: error))
            return []
        }
    }

    /// The `sample(...)` and `samples(_:)` functions of a struct, as visible as the struct.
    private static func sample(of declaration: some DeclGroupSyntax) throws -> DeclSyntax {
        guard let type = declaration.as(StructDeclSyntax.self) else {
            throw SampleError(
                "attach it to a struct or an enum; sample() builds a struct with its memberwise initializer "
                    + "and an enum with one of its cases"
            )
        }
        let name = structName(of: type)
        let members = type.memberBlock.members
        let initializer = try SampleInitializer.chosen(in: members, of: type.name)
        let parameters =
            try initializer.map { initializer in
                try initializer.parameters(in: name, marks: SampleDefaultMark.marks(in: members))
            } ?? memberwiseParameters(of: members, in: name)
        let declarationPrefix = (initializer?.carriedAttributes ?? "") + accessPrefix(of: type.modifiers)
        let fields = parameters.map { parameter in
            "\(parameter.declaredName): \(parameter.type) = \(parameter.value)"
        }
        let list = fields.joined(separator: ",\n")
        let arguments = parameters.map { parameter in parameter.argument }.joined(separator: ", ")
        return """
            #if DEBUG
            /// A complete value for tests, with a default for every property the test doesn't name.
            \(raw: declarationPrefix)static func sample(
            \(raw: list)
            ) -> Self {
            Self(\(raw: arguments))
            }

            /// `count` complete values for tests, the same on every call, whose UUIDs, whole numbers
            /// and strings differ by their place in the list, from 1. Every other property has the
            /// default `sample(...)` gives it.
            \(raw: declarationPrefix)static func samples(_ count: Swift.Int) -> [Self] {
            \(raw: samplesBody(of: parameters))
            }
            #endif
            """
    }

    /// The parameters of a struct's memberwise initializer: one for each stored property it takes.
    private static func memberwiseParameters(
        of members: MemberBlockItemListSyntax,
        in name: String
    ) throws -> [SampleParameter] {
        try members
            .compactMap { member in member.decl.as(VariableDeclSyntax.self) }
            .flatMap { variable in try SampleParameter.parameters(of: variable, in: name) }
    }

    /// The `sample()` of an enum, as visible as the enum: the case `SampleEnumCase` picks.
    private static func sample(of type: EnumDeclSyntax) throws -> DeclSyntax {
        let sampleCase = try SampleEnumCase.sampleCase(of: type)
        return """
            #if DEBUG
            /// A fixed case for tests, with a default for every associated value.
            \(raw: accessPrefix(of: type.modifiers))static func sample() -> Self {
            \(raw: sampleCase.value)
            }
            #endif
            """
    }

    /// The access level a generated function needs to be as visible as its type, with a space after
    /// it: `public ` or `package `, and nothing for any other level, which is the default.
    private static func accessPrefix(of modifiers: DeclModifierListSyntax) -> String {
        let access = modifiers.first { modifier in modifier.name.text == "public" || modifier.name.text == "package" }
        return access.map { modifier in modifier.name.text + " " } ?? ""
    }

    /// The struct's name as a string in a sample, without the backticks a keyword name needs.
    private static func structName(of type: StructDeclSyntax) -> String {
        type.name.text.filter { character in character != "`" }
    }

    /// The body of `samples(_:)`: the struct's `sample(...)` at each place from 1 to `count`,
    /// passed only the values that differ by place. A negative `count` gives an empty list, as 0
    /// does. `stride` names its module, so a property of the struct named `stride` can't hide it.
    private static func samplesBody(of parameters: [SampleParameter]) -> String {
        let numbered = parameters.compactMap { parameter in
            parameter.numberedValue.map { value in "\(parameter.name): \(value)" }
        }
        let places = "Swift.stride(from: 1, through: count, by: 1)"
        guard !numbered.isEmpty else {
            return "\(places).map { _ in Self.sample() }"
        }
        let list = numbered.joined(separator: ",\n")
        return """
            \(places).map { number in
            Self.sample(
            \(list)
            )
            }
            """
    }
}

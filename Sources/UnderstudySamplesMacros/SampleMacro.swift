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

/// `@Sample`: writes `static func sample(...)` on a struct, inside `#if DEBUG`, with one parameter
/// per property the memberwise initializer takes, each with a default, and a body that calls that
/// initializer; and beside it `static func samples(_:)`, a list of samples whose ids, whole
/// numbers and strings differ by their place in it.
public struct SampleMacro: MemberMacro {
    /// The `sample(...)` and `samples(_:)` functions, inside `#if DEBUG`.
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        do {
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
            throw SampleError("attach it to a struct; only a struct has a memberwise initializer to call")
        }
        let name = structName(of: type)
        let parameters = try type.memberBlock.members
            .compactMap { member in member.decl.as(VariableDeclSyntax.self) }
            .flatMap { variable in try SampleParameter.parameters(of: variable, in: name) }
        let access =
            type.modifiers
            .first { modifier in modifier.name.text == "public" || modifier.name.text == "package" }
            .map { modifier in modifier.name.text + " " } ?? ""
        let fields = parameters.map { parameter in "\(parameter.name): \(parameter.type) = \(parameter.value)" }
        let list = fields.joined(separator: ",\n")
        let arguments = parameters.map { parameter in "\(parameter.name): \(parameter.name)" }.joined(separator: ", ")
        return """
            #if DEBUG
            /// A complete value for tests, with a default for every property the test doesn't name.
            \(raw: access)static func sample(
            \(raw: list)
            ) -> Self {
            Self(\(raw: arguments))
            }

            /// `count` complete values for tests, the same on every call, whose UUIDs, whole numbers
            /// and strings differ by their place in the list, from 1. Every other property has the
            /// default `sample(...)` gives it.
            \(raw: access)static func samples(_ count: Swift.Int) -> [Self] {
            \(raw: samplesBody(of: parameters))
            }
            #endif
            """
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

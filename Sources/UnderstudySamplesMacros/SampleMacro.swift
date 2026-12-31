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

/// `@Sample`: writes `static func sample(...)` on a struct or a class, inside `#if DEBUG`, with a
/// default for each parameter and a body that calls the type's initializer: the `init` it chooses
/// among the type's own, with one parameter per parameter of that `init`, or else a struct's
/// memberwise initializer, with one parameter per property it takes, or a class's implicit
/// `init()`; and beside it `static func samples(_:)`, a list of samples whose ids, whole numbers
/// and strings differ by their place in it. On an enum it writes `static func sample()`, which
/// returns the case marked `@SampleCase`, or else the first case it doesn't skip, with a default
/// for each of its associated values.
public struct SampleMacro: MemberMacro {
    /// Leaves the code as it was written, already laid out. Laying it out again took swift-syntax a
    /// share of each expansion's work, which every build of a test target waits for.
    public static var formatMode: FormatMode {
        .disabled
    }

    /// The `sample(...)` and `samples(_:)` functions of a struct or a class, or the `sample()` of
    /// an enum, inside `#if DEBUG`.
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

    /// The `sample(...)` and `samples(_:)` functions of a struct or a class.
    ///
    /// - Throws: `SampleError` for an actor or any other declaration.
    private static func sample(of declaration: some DeclGroupSyntax) throws -> DeclSyntax {
        if let type = declaration.as(StructDeclSyntax.self) {
            return try sample(of: type)
        }
        if let type = declaration.as(ClassDeclSyntax.self) {
            return try sample(of: type)
        }
        if declaration.is(ActorDeclSyntax.self) {
            throw SampleError(
                "an actor gets no sample(...) yet; attach it to a struct, a class or an enum, whose values "
                    + "a test can build in one plain call"
            )
        }
        throw SampleError(
            "attach it to a struct, a class or an enum; sample() builds a struct or a class with an "
                + "initializer and an enum with one of its cases"
        )
    }

    /// The `sample(...)` and `samples(_:)` functions of a struct, as visible as the struct: they
    /// call the struct's own `init`, or else its memberwise initializer.
    private static func sample(of type: StructDeclSyntax) throws -> DeclSyntax {
        let name = plainName(of: type.name)
        let members = type.memberBlock.members
        let initializer = try SampleInitializer.chosen(in: members, of: type.name)
        let parameters =
            try initializer.map { initializer in
                try initializer.parameters(in: name, marks: try SampleDefaultMark.marks(in: members))
            } ?? memberwiseParameters(of: members, in: name)
        let declarationPrefix = (initializer?.carriedAttributes ?? "") + accessPrefix(of: type.modifiers)
        return functions(of: parameters, prefix: declarationPrefix, resultType: "Self", initializer: "Self")
    }

    /// The `sample(...)` and `samples(_:)` functions of a class, as visible as the class: they call
    /// the class's own `init`, or else its implicit `init()`, and return the class's own type.
    private static func sample(of type: ClassDeclSyntax) throws -> DeclSyntax {
        let name = plainName(of: type.name)
        let members = type.memberBlock.members
        let marks = try SampleDefaultMark.marks(in: members)
        let initializer = try SampleInitializer.chosen(in: members, of: type.name)
        let parameters: [SampleParameter]
        if let initializer {
            parameters = try initializer.parameters(in: name, marks: marks)
        } else {
            try SampleClass.requireImplicitInitializer(in: members, marks: marks)
            parameters = []
        }
        let declarationPrefix = (initializer?.carriedAttributes ?? "") + accessPrefix(of: type.modifiers)
        // `.init`, because a parameter named like the class would hide the class's name in the
        // body of `sample(...)`.
        return functions(
            of: parameters,
            prefix: declarationPrefix,
            resultType: SampleClass.resultType(of: type),
            initializer: ".init"
        )
    }

    /// The `sample(...)` that passes `parameters` to `initializer`, which builds a `resultType`,
    /// and the `samples(_:)` beside it, each starting with `prefix`, inside `#if DEBUG`.
    private static func functions(
        of parameters: [SampleParameter],
        prefix declarationPrefix: String,
        resultType: String,
        initializer: String
    ) -> DeclSyntax {
        let fields = parameters.map { parameter in
            "\(parameter.declaredName): \(parameter.type) = \(parameter.value)"
        }
        let list = fields.isEmpty ? "" : "\n\(fields.joined(separator: ",\n").indented)\n"
        let arguments = parameters.map { parameter in parameter.argument }.joined(separator: ", ")
        return """
            #if DEBUG
            /// A complete value for tests, with a default for every property the test doesn't name.
            \(raw: declarationPrefix)static func sample(\(raw: list)) -> \(raw: resultType) {
            \(raw: "\(initializer)(\(arguments))".indented)
            }

            /// `count` complete values for tests, the same on every call, whose UUIDs, whole
            /// numbers and strings differ by their place in the list, from 1. Every other property
            /// has the default `sample(...)` gives it.
            \(raw: declarationPrefix)static func samples(_ count: Swift.Int) -> [\(raw: resultType)] {
            \(raw: samplesBody(of: parameters).indented)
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
            \(raw: sampleCase.value.indented)
            }
            #endif
            """
    }

    /// The access level a generated function needs to be as visible as its type, with a space after
    /// it: `public ` for an open or public type, `package `, and nothing for any other level.
    private static func accessPrefix(of modifiers: DeclModifierListSyntax) -> String {
        // An open class's members can't be open when they are static, so they are public.
        let access = modifiers.first { modifier in ["open", "public", "package"].contains(modifier.name.text) }
        return access.map { modifier in modifier.name.text == "open" ? "public " : modifier.name.text + " " } ?? ""
    }

    /// A type's name as a string in a sample, without the backticks a keyword name needs.
    private static func plainName(of name: TokenSyntax) -> String {
        name.text.filter { character in character != "`" }
    }

    /// The body of `samples(_:)`: the struct's `sample(...)` at each place from 1 to `count`,
    /// passed only the values that differ by place. A negative `count` gives an empty list, as 0
    /// does. `stride` names its module, so a property of the struct named `stride` can't hide it.
    private static func samplesBody(of parameters: [SampleParameter]) -> String {
        let numbered = parameters.compactMap { parameter in
            parameter.numberedValue.map { value in "\(SampleParameter.callLabel(parameter.name)): \(value)" }
        }
        let places = "Swift.stride(from: 1, through: count, by: 1)"
        guard !numbered.isEmpty else {
            return "\(places).map { _ in Self.sample() }"
        }
        let list = numbered.joined(separator: ",\n")
        return """
            \(places).map { number in
                Self.sample(
            \(list.indented.indented)
                )
            }
            """
    }
}

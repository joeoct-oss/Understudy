//
//  SampleClass.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// What `@Sample` reads from a class that a struct doesn't need: the type its sample returns, and
/// whether it has the implicit `init()` to call when it declares no `init` of its own.
enum SampleClass {
    /// The type a class's `sample(...)` returns and builds: the class's own name, with its generic
    /// parameters. Not `Self`, since building `Self` in a class that can be subclassed would need a
    /// `required init`, and `[Self]` can't be the result of `samples(_:)` in any class.
    static func resultType(of type: ClassDeclSyntax) -> String {
        let parameterNames = type.genericParameterClause?.parameters.map { parameter in parameter.name.text }
        guard let parameterNames else {
            return type.name.text
        }
        return type.name.text + "<" + parameterNames.joined(separator: ", ") + ">"
    }

    /// Checks that a class with no `init` of its own has its implicit `init()`, which it has when
    /// every stored property has a value of its own, and that no `@SampleDefault` mark waits for a
    /// parameter `init()` doesn't have.
    ///
    /// - Throws: `SampleError` at the first stored property with no value, or at a mark.
    static func requireImplicitInitializer(
        in members: MemberBlockItemListSyntax,
        marks: [SampleDefaultMark]
    ) throws {
        let variables = members.compactMap { member in member.decl.as(VariableDeclSyntax.self) }
        for variable in variables {
            try requireValues(in: variable)
        }
        let noParameters: [FunctionParameterSyntax] = []
        try SampleDefaultMark.requireUsed(marks, by: noParameters)
    }

    /// Checks that each stored property a declaration binds has a value of its own: an initial
    /// value, or `nil` for an optional `var`. A static or lazy property needs none, and neither
    /// does one that may have a property wrapper, which the compiler checks instead.
    private static func requireValues(in variable: VariableDeclSyntax) throws {
        let needsNone =
            variable.modifiers.contains { modifier in
                ["static", "class", "lazy"].contains(modifier.name.text)
            } || variable.attributes.contains { element in mayBeWrapper(element) }
        let isVar = variable.bindingSpecifier.tokenKind == .keyword(.var)
        guard !needsNone else {
            return
        }
        let bindings = Array(variable.bindings)
        let missing = bindings.indices.first { index in
            let binding = bindings[index]
            // `var first, second: String?` writes the type once, on the last name, for both.
            let sharedAnnotation = bindings[index...].lazy.compactMap(\.typeAnnotation).first
            let startsAsNil = isVar && sharedAnnotation.map { annotation in isOptional(annotation.type) } == true
            return SampleParameter.isStored(binding) && binding.initializer == nil && !startsAsNil
        }.map { index in bindings[index] }
        guard let missing else {
            return
        }
        throw SampleError(
            "give '\(missing.pattern.trimmedDescription)' an initial value, or declare an init for "
                + "sample(...) to call, because a class has no memberwise initializer",
            at: missing
        )
    }

    /// Whether an attribute may be a property wrapper, whose `init()` would give the property its
    /// value: one written with a type's name, which `@Sample` can't look up, other than its own
    /// `@SampleDefault` and `@MainActor`. An attribute inside `#if` may be one too.
    private static func mayBeWrapper(_ element: AttributeListSyntax.Element) -> Bool {
        guard let attribute = element.as(AttributeSyntax.self) else {
            return true
        }
        let written = attribute.attributeName.trimmedDescription.filter { character in character != "`" }
        let name = written.split(separator: ".").last.map(String.init) ?? written
        let startsWithCapital = name.first?.isUppercase == true
        let isKnown = SampleAttributeName.matches(attribute, "SampleDefault") || name == "MainActor"
        return startsWithCapital && !isKnown
    }

    /// Whether a type is written as an optional, which a `var` of that type starts as `nil`.
    private static func isOptional(_ type: TypeSyntax) -> Bool {
        if type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return true
        }
        return type.as(IdentifierTypeSyntax.self)?.name.text == "Optional"
    }
}

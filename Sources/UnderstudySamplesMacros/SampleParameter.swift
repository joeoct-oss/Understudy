//
//  SampleParameter.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// One parameter of `sample(...)`: a property the memberwise initializer takes, or a parameter of
/// the `init` the type declares for `sample(...)` to call, with its default.
struct SampleParameter {
    /// The default of every type that has a fixed one, by the name the struct writes it with.
    private static let fixedDefaults: [String: String] = {
        // `var` because the loop below adds every number type.
        var defaults = [
            "String": #""""#,
            "Substring": #""""#,
            "Bool": "false",
            "Date": "Date(timeIntervalSince1970: 0)",
            "UUID": #"UUID(uuidString: "00000000-0000-0000-0000-000000000000")!"#,
            "URL": #"URL(string: "https://example.com")!"#,
        ]
        let numbers = [
            "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
            "Double", "Float", "CGFloat", "Decimal",
        ]
        for number in numbers {
            defaults[number] = "0"
        }
        return defaults
    }()

    /// The whole-number types a list of samples numbers, besides `Int`.
    private static let wholeNumbers: Set<String> = [
        "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
    ]

    /// The label a test passes the value with.
    let name: String
    /// The parameter as `sample(...)` declares it before its type: the label, and the name its body
    /// reads when that differs, such as `for owner`.
    let declaredName: String
    /// The argument `sample(...)` passes on, such as `name: name`, or `name` alone for an `init`
    /// parameter written with no label.
    let argument: String
    let type: String
    let value: String
    /// The value at place `number` in `samples(_:)`, as code that reads `number`, or `nil` when it
    /// is `value` in every element.
    let numberedValue: String?

    /// The parameters a `var` or `let` declaration of the struct named `structName` gives. A static
    /// or computed property and a `let` that has its value give none, because the memberwise
    /// initializer doesn't take them. A lazy one gives none either: it keeps its own first value.
    static func parameters(of variable: VariableDeclSyntax, in structName: String) throws -> [SampleParameter] {
        let leftOut = variable.modifiers.contains { modifier in
            ["static", "class", "lazy"].contains(modifier.name.text)
        }
        let isLet = variable.bindingSpecifier.tokenKind == .keyword(.let)
        guard !leftOut else {
            return []
        }
        let chosen = SampleDefaultMark.value(in: variable.attributes)
        return try variable.bindings.compactMap { binding in
            guard isStored(binding), !(isLet && binding.initializer != nil) else {
                return nil
            }
            guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
                throw SampleError(
                    "declare each property on its own, such as 'let x: Int', so each gets its own "
                        + "sample(...) parameter",
                    at: binding.pattern
                )
            }
            let name = pattern.identifier.text
            guard let type = binding.typeAnnotation?.type else {
                throw SampleError("give '\(name)' a type, because its sample(...) parameter needs one", at: binding)
            }
            let authorsValue = chosen ?? binding.initializer?.value.trimmedDescription
            return SampleParameter(
                name: name,
                declaredName: name,
                argument: "\(name): \(name)",
                type: type.trimmedDescription,
                value: authorsValue ?? defaultValue(of: type),
                numberedValue: authorsValue == nil ? numberedValue(of: type, in: structName) : nil
            )
        }
    }

    /// Whether a property is stored: it has no accessors, or only `willSet` and `didSet`.
    static func isStored(_ binding: PatternBindingSyntax) -> Bool {
        switch binding.accessorBlock?.accessors {
        case .none:
            return true
        case .accessors(let accessors):
            return accessors.allSatisfy { accessor in ["willSet", "didSet"].contains(accessor.accessorSpecifier.text) }
        case .getter:
            return false
        }
    }

    /// The default of a type: `nil` for an optional, an empty collection, a fixed value for the
    /// types in `fixedDefaults`, and the type's own `.sample()` for any other, so a type with
    /// `@Sample` just works, and the compiler reports a type without one at this parameter. An
    /// enum's associated values get theirs from here too.
    static func defaultValue(of type: TypeSyntax) -> String {
        if type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return "nil"
        }
        if type.is(ArrayTypeSyntax.self) {
            return "[]"
        }
        if type.is(DictionaryTypeSyntax.self) {
            return "[:]"
        }
        let name = plainName(of: type)
        switch name {
        case "Optional":
            return "nil"
        case "Array", "Set":
            return "[]"
        case "Dictionary":
            return "[:]"
        default:
            return fixedDefaults[name] ?? ".sample()"
        }
    }

    /// The name of a type as written, with the module left out when it is `Swift` or `Foundation`,
    /// so `Swift.Int` is read as `Int`. Any other type, such as a nested or generic one, gets "".
    private static func plainName(of type: TypeSyntax) -> String {
        if let identifier = type.as(IdentifierTypeSyntax.self) {
            return identifier.name.text
        }
        guard let member = type.as(MemberTypeSyntax.self),
            let module = member.baseType.as(IdentifierTypeSyntax.self),
            ["Swift", "Foundation"].contains(module.name.text)
        else {
            return ""
        }
        return member.name.text
    }

    /// The value at place `number` of a property its author gave no value: the numbered UUID, the
    /// number itself for a whole number, and the struct's name and the number for a string, such as
    /// "Product 2". A smaller whole number names its type with `Swift.`, so a type of the user's
    /// with the same name can't take its place. Any other type gets `nil`, so it keeps its default
    /// in every element.
    static func numberedValue(of type: TypeSyntax, in structName: String) -> String? {
        let name = plainName(of: type)
        switch name {
        case "UUID":
            return "UnderstudySamples.SampleValues.uuid(numbered: number)"
        case "Int":
            return "number"
        case "String", "Substring":
            return #""\#(structName) \(number)""#
        default:
            return wholeNumbers.contains(name) ? "Swift.\(name)(truncatingIfNeeded: number)" : nil
        }
    }

    /// A label as a call writes it: a keyword written in backticks, such as `default`, `let` or
    /// `var`, loses them, since a call takes any keyword but `inout` as a label and warns about the
    /// backticks. `inout` and a raw identifier such as `item count`, which is no plain word, keep
    /// them.
    static func callLabel(_ label: String) -> String {
        let plainLabel = unescaped(label)
        let isPlainWord =
            plainLabel.first.map { first in !first.isNumber } == true
            && plainLabel.allSatisfy { character in character.isLetter || character.isNumber || character == "_" }
        return isPlainWord && plainLabel != "inout" ? plainLabel : label
    }

    /// A name or label without the backticks it may be written in: `` `default` `` and `default`
    /// name the same thing.
    static func unescaped(_ name: String) -> String {
        name.filter { character in character != "`" }
    }
}

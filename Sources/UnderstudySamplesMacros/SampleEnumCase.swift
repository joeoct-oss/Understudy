//
//  SampleEnumCase.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// One case of an enum with `@Sample`, as the code that builds it, with a default for each
/// associated value.
struct SampleEnumCase {
    /// The case as code, such as `.paid(receiptNumber: "", amount: 0)`.
    let value: String
    /// Whether building the case builds the enum again, so `sample()` must pick another case: the
    /// case is `indirect`, or one of its values needs the enum's own `.sample()`.
    let isRecursive: Bool

    /// The case `sample()` returns: the first case written that isn't recursive.
    ///
    /// - Throws: `SampleError` when the enum has no case, or when every case is recursive.
    static func sampleCase(of type: EnumDeclSyntax) throws -> SampleEnumCase {
        let enumName = plainText(of: type.name)
        let cases = type.memberBlock.members
            .compactMap { member in member.decl.as(EnumCaseDeclSyntax.self) }
            .flatMap { declaration in enumCases(of: declaration, in: enumName) }
        guard !cases.isEmpty else {
            throw SampleError("give the enum a case, because sample() returns one of its cases")
        }
        guard let chosen = cases.first(where: { enumCase in !enumCase.isRecursive }) else {
            throw SampleError(
                "give the enum a case that doesn't hold the enum itself, such as one with no values; "
                    + "every case does, so sample() would never finish building one"
            )
        }
        return chosen
    }

    /// The text of a name without the backticks a keyword name needs.
    private static func plainText(of token: TokenSyntax) -> String {
        token.text.filter { character in character != "`" }
    }

    /// The cases one `case` declaration lists, such as `case pending, paid(amount: Decimal)`.
    private static func enumCases(of declaration: EnumCaseDeclSyntax, in enumName: String) -> [SampleEnumCase] {
        let isIndirect = declaration.modifiers.contains { modifier in modifier.name.text == "indirect" }
        return declaration.elements.map { element in
            let holdsItself =
                element.parameterClause?.parameters.contains { parameter in
                    parameter.defaultValue == nil && holdsTheEnum(parameter.type, named: enumName)
                } ?? false
            return SampleEnumCase(value: value(of: element), isRecursive: isIndirect || holdsItself)
        }
    }

    /// Whether a value of this type needs the enum's own `.sample()`: its default is a `.sample()`
    /// call, and the type names the enum or `Self`, such as `Node` or `Box<Node>`. An optional or a
    /// collection of the enum defaults to `nil` or empty, so it doesn't. A type of the same name
    /// inside another type, such as `Catalog.Node`, isn't the enum.
    private static func holdsTheEnum(_ type: TypeSyntax, named enumName: String) -> Bool {
        guard SampleParameter.defaultValue(of: type) == ".sample()" else {
            return false
        }
        return type.tokens(viewMode: .sourceAccurate).contains { token in
            guard let identifier = token.parent?.as(IdentifierTypeSyntax.self), identifier.name == token else {
                return false
            }
            let name = plainText(of: token)
            return name == enumName || name == "Self"
        }
    }

    /// The code that builds a case: `.name` for a case with no values, and otherwise the name with
    /// each value's own default, or the default of its type, labelled as the case declares it.
    private static func value(of element: EnumCaseElementSyntax) -> String {
        let name = "." + element.name.text
        guard let parameters = element.parameterClause?.parameters else {
            return name
        }
        let arguments = parameters.map { parameter in argument(for: parameter) }
        return name + "(" + arguments.joined(separator: ", ") + ")"
    }

    /// One value of a case as an argument: `label: value`, or the value alone when the case
    /// declares it without a label, as in `case failed(String)` or `case failed(_ reason: String)`.
    private static func argument(for parameter: EnumCaseParameterSyntax) -> String {
        let chosenValue =
            parameter.defaultValue?.value.trimmedDescription
            ?? SampleParameter.defaultValue(of: parameter.type)
        guard let label = parameter.firstName, label.tokenKind != .wildcard else {
            return chosenValue
        }
        return label.text + ": " + chosenValue
    }
}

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
    /// Whether building the case may build the enum again, so `sample()` must pick another case:
    /// one of its values needs the enum's own `.sample()`, or the case is stored indirectly and one
    /// of its values needs any type's `.sample()`, which may hold the enum.
    let isRecursive: Bool

    /// The case `sample()` returns: the first case written that isn't recursive.
    ///
    /// - Throws: `SampleError` when the enum has no case, or when every case is recursive.
    static func sampleCase(of type: EnumDeclSyntax) throws -> SampleEnumCase {
        let enumName = plainText(of: type.name)
        let enumIsIndirect = isIndirect(type.modifiers)
        let cases = type.memberBlock.members
            .compactMap { member in member.decl.as(EnumCaseDeclSyntax.self) }
            .flatMap { declaration in enumCases(of: declaration, in: enumName, enumIsIndirect: enumIsIndirect) }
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

    /// Whether a declaration is marked `indirect`.
    private static func isIndirect(_ modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains { modifier in modifier.name.text == "indirect" }
    }

    /// The cases one `case` declaration lists, such as `case pending, paid(amount: Decimal)`. A
    /// value that needs a `.sample()` may hold the enum when the case is stored indirectly, as in
    /// `indirect enum Carrier { case full(Crate) }` where `Crate` holds a `Carrier`, so such a case
    /// counts as recursive. A value with a fixed default, an optional or a collection can't.
    private static func enumCases(
        of declaration: EnumCaseDeclSyntax,
        in enumName: String,
        enumIsIndirect: Bool
    ) -> [SampleEnumCase] {
        let caseIsIndirect = enumIsIndirect || isIndirect(declaration.modifiers)
        return declaration.elements.map { element in
            let sampledValues: [EnumCaseParameterSyntax] =
                element.parameterClause?.parameters.filter { parameter in
                    parameter.defaultValue == nil && SampleParameter.defaultValue(of: parameter.type) == ".sample()"
                } ?? []
            let holdsItself = sampledValues.contains { parameter in namesTheEnum(parameter.type, named: enumName) }
            let mayHoldItself = caseIsIndirect && !sampledValues.isEmpty
            return SampleEnumCase(value: value(of: element), isRecursive: holdsItself || mayHoldItself)
        }
    }

    /// Whether a type that needs a `.sample()` names the enum or `Self`, such as `Node` or
    /// `Box<Node>`. A type of the same name inside another type, such as `Catalog.Node`, isn't the
    /// enum.
    private static func namesTheEnum(_ type: TypeSyntax, named enumName: String) -> Bool {
        type.tokens(viewMode: .sourceAccurate).contains { token in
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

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
    /// The cases `sample()` can return, as its errors describe them.
    private static let returnableCase =
        "one outside '#if', with no '@available' mark, that doesn't hold the enum, such as a case with no values"

    /// The case as code, such as `.paid(receiptNumber: "", amount: 0)`.
    let value: String
    /// Whether `sample()` passes over the case for the next one: the case is marked `@available`,
    /// so it may not exist where `sample()` is built, or building it may build the enum again,
    /// because one of its values needs the enum's own `.sample()`, or the case is stored indirectly
    /// and one of its values needs any type's `.sample()`, which may hold the enum.
    let isSkipped: Bool

    /// The case `sample()` returns: the case marked `@SampleCase` if one is, and otherwise the
    /// first case written outside `#if` that isn't skipped. A case inside `#if` may not exist in
    /// the build that calls `sample()`, so it is never picked.
    ///
    /// - Throws: `SampleError` when the enum has no case, when no case can be picked, or when the
    ///   mark can't be used, at the mark.
    static func sampleCase(of type: EnumDeclSyntax) throws -> SampleEnumCase {
        let enumName = plainText(of: type.name)
        let enumIsIndirect = isIndirect(type.modifiers)
        let declarations = type.memberBlock.members.compactMap { member in member.decl.as(EnumCaseDeclSyntax.self) }
        if let mark = try SampleCaseMark.onlyMark(in: type) {
            return try markedCase(mark, among: declarations, in: enumName, enumIsIndirect: enumIsIndirect)
        }
        let cases = declarations.flatMap { declaration in
            enumCases(of: declaration, in: enumName, enumIsIndirect: enumIsIndirect)
        }
        if let chosen = cases.first(where: { enumCase in !enumCase.isSkipped }) {
            return chosen
        }
        guard !cases.isEmpty || hasConditionalCase(type) else {
            throw SampleError("give the enum a case, because sample() returns one of its cases")
        }
        throw SampleError(
            "give the enum a case sample() can return: " + returnableCase
        )
    }

    /// The case a `@SampleCase` mark is on. The mark is refused when it is on a line that declares
    /// more than one case, since it would mark them all, and when the case is one `sample()` would
    /// skip, since the mark can't make that case safe to build.
    private static func markedCase(
        _ mark: SampleCaseMark,
        among declarations: [EnumCaseDeclSyntax],
        in enumName: String,
        enumIsIndirect: Bool
    ) throws -> SampleEnumCase {
        guard mark.declaration.elements.count == 1 else {
            throw SampleError(
                "declare the marked case on its own line, such as '@SampleCase case paid', because the mark "
                    + "marks every case its line declares",
                at: mark.attribute
            )
        }
        let isWrittenOutsideConditional = declarations.contains { declaration in declaration.id == mark.declaration.id }
        let markedCases = enumCases(of: mark.declaration, in: enumName, enumIsIndirect: enumIsIndirect)
        guard isWrittenOutsideConditional, let chosen = markedCases.first, !chosen.isSkipped else {
            throw SampleError(
                "mark a case sample() can return: " + returnableCase,
                at: mark.attribute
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
        let hasAvailability = declaration.attributes.contains { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "available"
        }
        return declaration.elements.map { element in
            let sampledValues: [EnumCaseParameterSyntax] =
                element.parameterClause?.parameters.filter { parameter in
                    parameter.defaultValue == nil && SampleParameter.defaultValue(of: parameter.type) == ".sample()"
                } ?? []
            let holdsItself = sampledValues.contains { parameter in namesTheEnum(parameter.type, named: enumName) }
            let mayHoldItself = caseIsIndirect && !sampledValues.isEmpty
            return SampleEnumCase(
                value: value(of: element),
                isSkipped: hasAvailability || holdsItself || mayHoldItself
            )
        }
    }

    /// Whether the enum declares a case inside `#if`, at any depth.
    private static func hasConditionalCase(_ type: EnumDeclSyntax) -> Bool {
        type.memberBlock.members.contains { member in
            guard let conditional = member.decl.as(IfConfigDeclSyntax.self) else {
                return false
            }
            return conditional.tokens(viewMode: .sourceAccurate).contains { token in
                token.tokenKind == .keyword(.case) && token.parent?.is(EnumCaseDeclSyntax.self) == true
            }
        }
    }

    /// Whether a type that needs a `.sample()` names the enum or `Self`, such as `Node` or
    /// `Box<Node>`. A type of the same name inside another type, such as `Catalog.Node`, isn't the
    /// enum, and neither is a type nested in the enum, such as `Node.Payload`.
    private static func namesTheEnum(_ type: TypeSyntax, named enumName: String) -> Bool {
        type.tokens(viewMode: .sourceAccurate).contains { token in
            guard let identifier = token.parent?.as(IdentifierTypeSyntax.self), identifier.name == token,
                !isQualifier(identifier)
            else {
                return false
            }
            let name = plainText(of: token)
            return name == enumName || name == "Self"
        }
    }

    /// Whether a type is the qualifier of a nested type, as `Node` is in `Node.Payload`.
    private static func isQualifier(_ identifier: IdentifierTypeSyntax) -> Bool {
        identifier.parent?.as(MemberTypeSyntax.self)?.baseType.id == identifier.id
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

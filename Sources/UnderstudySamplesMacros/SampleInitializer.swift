//
//  SampleInitializer.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// An `init` written in the body of a type with `@Sample`, which its `sample(...)` may call in
/// place of the memberwise initializer the type no longer has.
struct SampleInitializer {
    /// The `init` declaration.
    let declaration: InitializerDeclSyntax
    /// The `@SampleInit` mark on it, if it has one.
    let mark: AttributeSyntax?
    /// Whether it is declared inside `#if`, so it may not exist where `sample(...)` is built.
    let isInsideCondition: Bool

    /// The `@available` and `@MainActor` attributes of the `init`, each on its own line, which
    /// `sample(...)` and `samples(_:)` carry too, so they are only as available as the `init` they
    /// call, and on its actor. Another global actor can't be told apart from other attributes by
    /// name, so it isn't carried.
    var carriedAttributes: String {
        declaration.attributes
            .compactMap { element in element.as(AttributeSyntax.self) }
            .filter { attribute in
                ["available", "MainActor", "_Concurrency.MainActor"].contains(
                    attribute.attributeName.trimmedDescription
                )
            }
            .map { attribute in attribute.trimmedDescription + "\n" }
            .joined()
    }

    /// Why `sample(...)` can't call the `init`, such as "a failable init", or `nil` when it can.
    private var refusal: String? {
        let effects = declaration.signature.effectSpecifiers
        let takesSomeType = declaration.signature.parameterClause.parameters.contains { parameter in
            parameter.type.as(SomeOrAnyTypeSyntax.self)?.someOrAnySpecifier.tokenKind == .keyword(.some)
        }
        if declaration.optionalMark != nil {
            return "a failable init"
        }
        if effects?.throwsClause != nil {
            return "a throwing init"
        }
        if effects?.asyncSpecifier != nil {
            return "an async init"
        }
        if declaration.genericParameterClause != nil || declaration.genericWhereClause != nil || takesSomeType {
            return "a generic init"
        }
        return nil
    }

    /// The `init` the type's `sample(...)` calls: the one marked `@SampleInit`, or else the only
    /// one written outside `#if`. `nil` when the type declares no `init`, so it keeps its
    /// memberwise initializer.
    ///
    /// - Throws: `SampleError` when the choice can't be made, at the mark or the type's name, or
    ///   when the chosen `init` can't be called from `sample(...)`, at that `init`.
    static func chosen(in members: MemberBlockItemListSyntax, of typeName: TokenSyntax) throws -> SampleInitializer? {
        let written = initializers(in: members, insideCondition: false)
        let marked = written.filter { initializer in initializer.mark != nil }
        if marked.count > 1, let secondMark = marked[1].mark {
            throw SampleError(
                "mark only one init with @SampleInit, because sample(...) calls one; remove this mark or "
                    + "the first one",
                at: secondMark
            )
        }
        if let only = marked.first {
            return try only.checkedForSample()
        }
        let unconditional = written.filter { initializer in !initializer.isInsideCondition }
        if unconditional.count > 1 {
            throw SampleError(
                "mark the init sample(...) calls with @SampleInit, because '\(typeName.text)' declares "
                    + "\(unconditional.count) of them",
                at: typeName
            )
        }
        if unconditional.isEmpty, !written.isEmpty {
            throw SampleError(
                "declare an init outside #if for sample(...) to call, because one inside #if may not "
                    + "exist where sample(...) is built",
                at: typeName
            )
        }
        return try unconditional.first?.checkedForSample()
    }

    /// The `init`s of a member list, in the order they are written, including those inside each
    /// clause of an `#if`, at any depth. A type nested in the type is not looked into.
    private static func initializers(
        in members: MemberBlockItemListSyntax,
        insideCondition: Bool
    ) -> [SampleInitializer] {
        members.flatMap { member -> [SampleInitializer] in
            if let declaration = member.decl.as(InitializerDeclSyntax.self) {
                let mark = SampleAttributeName.first(named: "SampleInit", in: declaration.attributes)
                return [SampleInitializer(declaration: declaration, mark: mark, isInsideCondition: insideCondition)]
            }
            guard let conditional = member.decl.as(IfConfigDeclSyntax.self) else {
                return []
            }
            return conditional.clauses
                .compactMap { clause in clause.elements?.as(MemberBlockItemListSyntax.self) }
                .flatMap { nested in initializers(in: nested, insideCondition: true) }
        }
    }

    /// The names `sample(...)` gives the parameters its `init` ignores, in order, such as
    /// `ignoredCount` for `count _: Int`, so each passes the caller's value on without its label
    /// clashing with a name the `init` reads or with another ignored parameter's name; `nil` for
    /// any other parameter. A number is added while a name is taken.
    private static func ignoredNames(
        of parameters: [FunctionParameterSyntax],
        avoiding readNames: Set<String>
    ) -> [String?] {
        // `var` because each name handed out is taken for the parameters after it. A name read
        // as `ignoredCount`, in backticks, takes `ignoredCount` too.
        var takenNames = Set(readNames.map(SampleParameter.unescaped))
        return parameters.map { parameter in
            guard parameter.secondName?.tokenKind == .wildcard else {
                return nil
            }
            // A label in backticks, such as `default` or the raw identifier `item count`, gives its
            // words: `ignoredDefault`, `ignoredItemCount`.
            let words = SampleParameter.unescaped(parameter.firstName.text)
                .split { character in !(character.isLetter || character.isNumber || character == "_") }
            let base = "ignored" + words.map { word in word.prefix(1).uppercased() + word.dropFirst() }.joined()
            let suffixes = [""] + (2...(takenNames.count + 2)).map { number in String(number) }
            let name =
                suffixes.lazy.map { suffix in base + suffix }.first { candidate in
                    !takenNames.contains(candidate)
                } ?? base
            takenNames.insert(name)
            return name
        }
    }

    /// The `sample(...)` parameter of one `init` parameter. One with no label gets the name its
    /// `init` reads it with as its label, so a test names it as it names every other, and one the
    /// `init` ignores, such as `value _: Int`, keeps its label and gets a name of its own. A
    /// specifier such as `consuming` is kept in the declaration and left out when choosing the
    /// default.
    private static func sampleParameter(
        of parameter: FunctionParameterSyntax,
        in typeName: String,
        chosen: String?,
        ignoredName: String?
    ) -> SampleParameter {
        let label = parameter.firstName.text
        let secondName = parameter.secondName.flatMap { token in token.tokenKind == .wildcard ? nil : token.text }
        let innerName = secondName ?? label
        let valueType = parameter.type.as(AttributedTypeSyntax.self)?.baseType ?? parameter.type
        let isUnlabeled = parameter.firstName.tokenKind == .wildcard
        let name = isUnlabeled ? innerName : label
        let authorsValue = chosen ?? parameter.defaultValue?.value.trimmedDescription
        // An ignored parameter's value goes on under a name of its own, so its label can't clash
        // with a name the init reads.
        let localName = ignoredName ?? innerName
        return SampleParameter(
            name: name,
            declaredName: isUnlabeled || localName == label ? name : "\(label) \(localName)",
            argument: isUnlabeled ? innerName : "\(SampleParameter.callLabel(label)): \(localName)",
            type: parameter.type.trimmedDescription,
            value: authorsValue ?? SampleParameter.defaultValue(of: valueType),
            numberedValue: authorsValue == nil ? SampleParameter.numberedValue(of: valueType, in: typeName) : nil
        )
    }

    /// Why `sample(...)` can't pass a parameter on, or `nil` when it can: an `inout` one needs a
    /// variable of the caller's, a variadic one can't have a default, an `@autoclosure` one would
    /// be handed a closure where it takes a value, and one with neither a label nor a name,
    /// `_: Int` or `_ _: Int`, has no name for a test to pass it by.
    private static func parameterRefusal(of parameter: FunctionParameterSyntax) -> String? {
        let attributed = parameter.type.as(AttributedTypeSyntax.self)
        let isInout = attributed?.specifiers.contains { specifier in specifier.trimmedDescription == "inout" }
        let isAutoclosure = attributed.map { type in
            SampleAttributeName.first(named: "autoclosure", in: type.attributes) != nil
        }
        if parameter.ellipsis != nil || isInout == true || isAutoclosure == true {
            return "sample(...) can't pass an inout, variadic or @autoclosure parameter such as this one; "
                + "mark another init with @SampleInit, or add one without it"
        }
        let innerName = parameter.secondName ?? parameter.firstName
        if parameter.firstName.tokenKind == .wildcard, innerName.tokenKind == .wildcard {
            return "give this parameter a name, such as 'value', because sample(...) passes each value "
                + "by name; or mark another init with @SampleInit"
        }
        return nil
    }

    /// The `sample(...)` parameters of the `init`'s parameters, in order. Each gets the value of
    /// the `@SampleDefault` mark that sets it (see `SampleDefaultMark.parameterIndex(in:)`), or
    /// else the `init`'s own default, or else the default of its type, as a property does.
    ///
    /// - Throws: `SampleError` at a `@SampleDefault` mark that is for none of the parameters.
    func parameters(in typeName: String, marks: [SampleDefaultMark]) throws -> [SampleParameter] {
        let parameters = Array(declaration.signature.parameterClause.parameters)
        try SampleDefaultMark.requireUsed(marks, by: parameters)
        // The first mark that sets a parameter wins, as the first matching mark always has.
        let chosenValues = marks.reduce(into: [Int: String]()) { values, mark in
            if let index = mark.parameterIndex(in: parameters), values[index] == nil {
                values[index] = mark.value
            }
        }
        let readNames = Set(
            parameters.compactMap { parameter in
                (parameter.secondName ?? parameter.firstName).tokenKind == .wildcard
                    ? nil : (parameter.secondName ?? parameter.firstName).text
            }
        )
        let ignoredNames = Self.ignoredNames(of: parameters, avoiding: readNames)
        return parameters.enumerated().map { index, parameter in
            Self.sampleParameter(
                of: parameter,
                in: typeName,
                chosen: chosenValues[index],
                ignoredName: ignoredNames[index]
            )
        }
    }

    /// The `init`, once it is known that `sample(...)` can call it and pass each of its
    /// parameters.
    ///
    /// - Throws: `SampleError` at the mark, for an `init` inside `#if`; at the `init`, for one that
    ///   can fail, throw, wait or take a type of the caller's choosing; at the parameter, for one
    ///   that is `inout`, variadic or has no name.
    private func checkedForSample() throws -> SampleInitializer {
        if isInsideCondition, let mark {
            throw SampleError(
                "move the init marked @SampleInit out of #if, because it may not exist where sample(...) "
                    + "is built",
                at: mark
            )
        }
        if let reason = refusal {
            throw SampleError(
                "sample(...) can't call \(reason), because it builds its value in one plain call; mark "
                    + "another init with @SampleInit, or add one that isn't",
                at: declaration.initKeyword
            )
        }
        let parameters = declaration.signature.parameterClause.parameters
        for parameter in parameters {
            if let reason = Self.parameterRefusal(of: parameter) {
                throw SampleError(reason, at: parameter)
            }
        }
        return self
    }
}

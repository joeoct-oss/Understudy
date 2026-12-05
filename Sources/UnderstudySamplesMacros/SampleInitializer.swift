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

    /// The `@available` attributes of the `init`, each on its own line, which `sample(...)` and
    /// `samples(_:)` carry too, so they are only as available as the `init` they call.
    var availability: String {
        declaration.attributes
            .compactMap { element in element.as(AttributeSyntax.self) }
            .filter { attribute in attribute.attributeName.trimmedDescription == "available" }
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

    /// The `sample(...)` parameter of one `init` parameter. One with no label gets the name its
    /// `init` reads it with as its label, so a test names it as it names every other.
    private static func sampleParameter(
        of parameter: FunctionParameterSyntax,
        in typeName: String,
        chosen: String?
    ) -> SampleParameter {
        let label = parameter.firstName.text
        let innerName = parameter.secondName?.text ?? label
        let isUnlabeled = parameter.firstName.tokenKind == .wildcard
        let name = isUnlabeled ? innerName : label
        let authorsValue = chosen ?? parameter.defaultValue?.value.trimmedDescription
        return SampleParameter(
            name: name,
            declaredName: isUnlabeled || innerName == label ? name : "\(label) \(innerName)",
            argument: isUnlabeled ? innerName : "\(label): \(innerName)",
            type: parameter.type.trimmedDescription,
            value: authorsValue ?? SampleParameter.defaultValue(of: parameter.type),
            numberedValue: authorsValue == nil ? SampleParameter.numberedValue(of: parameter.type, in: typeName) : nil
        )
    }

    /// Whether `sample(...)` can't pass a parameter on with a default: an `inout` one needs a
    /// variable of the caller's, and a variadic one can't have a default.
    private static func cannotBePassed(_ parameter: FunctionParameterSyntax) -> Bool {
        let isInout = parameter.type.as(AttributedTypeSyntax.self)?.specifiers.contains { specifier in
            specifier.trimmedDescription == "inout"
        }
        return parameter.ellipsis != nil || isInout == true
    }

    /// The `sample(...)` parameters of the `init`'s parameters, in order. Each gets the value of
    /// the `@SampleDefault` mark on the property of its name and type, or else the `init`'s own
    /// default, or else the default of its type, as a property does.
    ///
    /// - Throws: `SampleError` at a `@SampleDefault` mark that is for none of the parameters.
    func parameters(in typeName: String, marks: [SampleDefaultMark]) throws -> [SampleParameter] {
        let parameters = Array(declaration.signature.parameterClause.parameters)
        if let unused = marks.first(where: { mark in !parameters.contains { parameter in mark.isFor(parameter) } }) {
            throw SampleError(
                "'\(unused.propertyName)' isn't set by the init sample(...) calls, so this default has "
                    + "nowhere to go; give that init a '\(unused.propertyName)' parameter of the same "
                    + "type, or remove the mark",
                at: unused.attribute
            )
        }
        return parameters.map { parameter in
            let chosen = marks.first { mark in mark.isFor(parameter) }?.value
            return Self.sampleParameter(of: parameter, in: typeName, chosen: chosen)
        }
    }

    /// The `init`, once it is known that `sample(...)` can call it and pass each of its
    /// parameters.
    ///
    /// - Throws: `SampleError` at the mark, for an `init` inside `#if`; at the `init`, for one that
    ///   can fail, throw, wait or take a type of the caller's choosing; at the parameter, for one
    ///   that is `inout` or variadic.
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
        if let parameter = parameters.first(where: { parameter in Self.cannotBePassed(parameter) }) {
            throw SampleError(
                "sample(...) can't pass an inout or variadic parameter such as this one; mark another "
                    + "init with @SampleInit, or add one without it",
                at: parameter
            )
        }
        return self
    }
}

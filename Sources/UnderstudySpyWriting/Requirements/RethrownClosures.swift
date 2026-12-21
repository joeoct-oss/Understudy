//
//  RethrownClosures.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// How the macros read the closures a `rethrows` requirement takes: which ones throw, which ones
/// the spy can keep, and which shapes it refuses.
extension FunctionRequirement {
    /// The name of the private function `@GenerateSpies` writes for this requirement on a class.
    /// The requirement's body calls it with its own labels, so overloads reach their own spy. A
    /// `rethrows` requirement's forwarder doesn't take its throwing closures, so its name spells
    /// the base name and all its labels in order, each after its length: `run(first:)` and
    /// `run(second:)` get `__understudy_3run5first` and `__understudy_3run6second`, and
    /// `run(first:value:)` and `run(value:first:)` get different names though their forwarders
    /// both take only `value`. The lengths keep the parts apart, so `run(a_b:c:)` and
    /// `run(a:b_c:)` get different names, and no name of a function starts with a digit, so none
    /// of these is the forwarder of a function that drops nothing. Either way the base name loses
    /// its backticks: ``func `repeat`()`` gets `__understudy_repeat`.
    var forwarderName: String {
        guard !rethrownLabels.isEmpty else {
            return "__understudy_" + Self.unescaped(baseName)
        }
        let parts = ([baseName] + labels).map(Self.unescaped)
        return "__understudy_" + parts.map { part in "\(part.count)\(part)" }.joined()
    }

    /// Whether a type is a closure that throws, such as `() throws -> Void`,
    /// `@escaping (Int) async throws -> Void`, `(() throws -> Void)`, `(() throws -> Void)?`,
    /// `(() throws -> Void)!` or `Optional<() throws -> Void>`. A closure that throws `Never` or
    /// `Swift.Never`, with or without backticks, throws nothing, so it isn't one, unless `Never`
    /// is one of `generics`, the requirement's generic parameters; so does `(Never)`. An `inout`
    /// or `@autoclosure` closure isn't one either: the spy refuses it as such a parameter.
    static func isThrowingFunction(_ type: TypeSyntax, generics: [String: String]) -> Bool {
        if let function = type.as(FunctionTypeSyntax.self) {
            guard let throwsClause = function.effectSpecifiers?.throwsClause else {
                return false
            }
            guard let thrownType = throwsClause.type else {
                return true
            }
            let thrown = withoutParentheses(thrownType).trimmedDescription
            return generic(named: thrown, in: generics) != nil
                || !Effects.neverErrors.contains(unescaped(thrown))
        }
        if let wrapped = optionalWrapped(type) {
            return isThrowingFunction(wrapped, generics: generics)
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return !isRefusedWhenRecorded(type) && isThrowingFunction(attributed.baseType, generics: generics)
        }
        if let optional = type.as(OptionalTypeSyntax.self) {
            return isThrowingFunction(optional.wrappedType, generics: generics)
        }
        if let unwrapped = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return isThrowingFunction(unwrapped.wrappedType, generics: generics)
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1,
            let only = tuple.elements.first, only.firstName == nil
        {
            return isThrowingFunction(only.type, generics: generics)
        }
        return false
    }

    /// The type inside any parentheses around one unlabeled type: `Never` for `((Never))`.
    static func withoutParentheses(_ type: TypeSyntax) -> TypeSyntax {
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1,
            let only = tuple.elements.first, only.firstName == nil
        {
            return withoutParentheses(only.type)
        }
        return type
    }

    /// Whether a type is a closure, such as `() -> Void`, `@Sendable () -> Void` or `(() -> Void)`.
    static func isFunction(_ type: TypeSyntax) -> Bool {
        if type.is(FunctionTypeSyntax.self) {
            return true
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return isFunction(attributed.baseType)
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1,
            let only = tuple.elements.first, only.firstName == nil
        {
            return isFunction(only.type)
        }
        return false
    }

    /// Refuses a `rethrows` function whose throwing closure the macros can't see, because its
    /// type is a name, such as `_ body: Body` with `typealias Body = () throws -> Void`. Swift
    /// needs a throwing closure parameter for `rethrows`, so when none is written out, one is
    /// behind a name, and the spy would try to keep that closure, which doesn't escape. Also
    /// refuses one that takes a closure that doesn't throw or escape, such as
    /// `after finished: () -> Void`, which the spy records and so would try to keep.
    static func refuseHiddenRethrownClosure(
        in parameters: FunctionParameterListSyntax,
        named name: TokenSyntax,
        generics: [String: String],
        subject: String
    ) throws {
        // An `inout` or `@autoclosure` closure is written out too; it's refused where it's
        // recorded, with a message that names it.
        let isWrittenOut = parameters.contains { parameter in
            isThrowingFunction(parameter.type, generics: generics)
                || (isFunction(parameter.type) && isRefusedWhenRecorded(parameter.type))
        }
        if !isWrittenOut {
            throw UnderstudyError(
                "\(subject) rethrows a closure whose type is a name; write the type out or write it by hand",
                at: name
            )
        }
        // A closure that doesn't throw is recorded, so it must escape for the spy to keep it; an
        // `inout` or `@autoclosure` one is refused where it's recorded, as any such parameter is.
        // Variadic closures, `steps: () -> Void...`, arrive as an array, which always escapes.
        let kept = parameters.first { parameter in
            isFunction(parameter.type) && !isRefusedWhenRecorded(parameter.type)
                && !isThrowingFunction(parameter.type, generics: generics)
                && !isEscaping(parameter.type) && parameter.ellipsis == nil
        }
        if let kept {
            let keptName = (kept.secondName ?? kept.firstName).text
            let message =
                "\(subject) takes '\(keptName)', a closure its spy can't keep; "
                + "make it @escaping or write it by hand"
            throw UnderstudyError(message, at: kept.secondName ?? kept.firstName)
        }
    }

    /// The type an optional written as `Optional<Wrapped>` or `Swift.Optional<Wrapped>` wraps,
    /// with either name in backticks or not; `nil` for any other type.
    private static func optionalWrapped(_ type: TypeSyntax) -> TypeSyntax? {
        let name: TokenSyntax
        let clause: GenericArgumentClauseSyntax?
        if let identifier = type.as(IdentifierTypeSyntax.self) {
            (name, clause) = (identifier.name, identifier.genericArgumentClause)
        } else if let member = type.as(MemberTypeSyntax.self),
            unescaped(member.baseType.trimmedDescription) == "Swift"
        {
            (name, clause) = (member.name, member.genericArgumentClause)
        } else {
            return nil
        }
        guard unescaped(name.text) == "Optional", let arguments = clause?.arguments, arguments.count == 1,
            let wrapped = arguments.first
        else {
            return nil
        }
        return Syntax(wrapped.argument).as(TypeSyntax.self)
    }

    /// Whether a type is marked `inout` or `@autoclosure`, such as `inout () throws -> Void`, which
    /// the spy refuses when it records the parameter.
    private static func isRefusedWhenRecorded(_ type: TypeSyntax) -> Bool {
        guard let attributed = type.as(AttributedTypeSyntax.self) else {
            return false
        }
        let isInout = attributed.specifiers.contains { specifier in
            specifier.trimmedDescription.hasPrefix("inout")
        }
        let isAutoclosure = attributed.attributes.contains { attribute in
            attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "autoclosure"
        }
        return isInout || isAutoclosure
    }

    /// Whether a type is marked `@escaping`, such as `@escaping () -> Void`.
    private static func isEscaping(_ type: TypeSyntax) -> Bool {
        type.as(AttributedTypeSyntax.self)?.attributes.contains { attribute in
            attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "escaping"
        } ?? false
    }
}

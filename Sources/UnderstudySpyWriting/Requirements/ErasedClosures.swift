//
//  ErasedClosures.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// One argument of a ``Closure``.
    struct ClosureArgument {
        /// The type the recorded closure takes, such as `any Decodable` for `Value`.
        let type: String
        /// How it turns back into the caller's type; `nil` when it is passed on as it is.
        let erased: Erased?
    }

    /// A closure parameter with a generic parameter in what it takes or gives, such as a completion
    /// handler, as its spy records it.
    struct Closure {
        /// Its attributes with a space after each, such as `@Sendable `; empty when it has none.
        let attributes: String
        /// What it takes.
        let arguments: [ClosureArgument]
        /// Its effects with a space before them, such as ` async throws`; empty when it has none.
        let effects: String
        /// Whether its `throws` names an error type.
        let hasTypedThrow: Bool
        /// Whether calling it needs `try`.
        let throwsError: Bool
        /// Whether calling it needs `await`.
        let isAsync: Bool
        /// The type the recorded closure gives.
        let resultType: String
        /// How what it gives turns into ``resultType``; `nil` when it has no generic parameter.
        let result: Erased?
    }

    /// How a spy records a closure with a generic parameter in what it takes or gives: as a closure
    /// over the types the spy records, which calls the one the caller passed. `nil` for any other
    /// type, and for a closure such a call can't be written for: one with an attribute other than
    /// `@Sendable` or a global actor, an `inout` or variadic argument, a typed `throws` of a
    /// generic parameter, or another closure with a generic parameter in it.
    static func erasedClosure(_ type: TypeSyntax, generics: [String: String]) -> Erased? {
        let attributed = type.as(AttributedTypeSyntax.self)
        let attributes = attributed?.attributes ?? []
        guard let function = (attributed?.baseType ?? type).as(FunctionTypeSyntax.self),
            attributed?.specifiers.isEmpty != false, attributes.allSatisfy(isKeptByClosure),
            mentionsGeneric(function.parameters, generics) || mentionsGeneric(function.returnClause, generics),
            let arguments = erasedArguments(of: function, generics: generics),
            !(function.effectSpecifiers.map { effects in mentionsGeneric(effects, generics) } ?? false)
        else {
            return nil
        }
        let returned = function.returnClause.type
        let result = erased(returned, generics: generics, keepingClosures: false)
        if result == nil, mentionsGeneric(returned, generics) {
            return nil
        }
        let effects = function.effectSpecifiers
        let closure = Closure(
            attributes: attributes.map { attribute in attribute.trimmedDescription + " " }.joined(),
            arguments: arguments,
            effects: effects.map { effects in " " + effects.trimmedDescription } ?? "",
            hasTypedThrow: effects?.throwsClause?.type != nil,
            throwsError: isThrowingFunction(TypeSyntax(function), generics: generics),
            isAsync: effects?.asyncSpecifier != nil,
            resultType: result?.type ?? returned.trimmedDescription,
            result: result
        )
        let types = arguments.map(\.type).joined(separator: ", ")
        return Erased(
            written: type.trimmedDescription,
            type: "\(closure.attributes)(\(types))\(closure.effects) -> \(closure.resultType)",
            closure: closure
        )
    }

    /// Whether the closure that calls the caller's can carry `attribute`.
    private static func isKeptByClosure(_ attribute: AttributeListSyntax.Element) -> Bool {
        let name = attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription ?? ""
        return name == "Sendable" || name == "Swift.Sendable" || name.hasSuffix("Actor")
    }

    /// What the closure `function` takes, as a spy records it; `nil` when a call can't pass one of
    /// them on.
    private static func erasedArguments(
        of function: FunctionTypeSyntax,
        generics: [String: String]
    ) -> [ClosureArgument]? {
        // `var` because the loop below adds each argument.
        var arguments: [ClosureArgument] = []
        for element in function.parameters {
            let attributed = element.type.as(AttributedTypeSyntax.self)
            let isPassedOn =
                element.ellipsis == nil && attributed?.specifiers.isEmpty != false
                && attributed?.attributes.contains(where: isAutoclosure) != true
            let erased =
                erased(element.type, generics: generics, keepingClosures: false)
                ?? erasedMetatype(element.type, generics: generics)
            guard isPassedOn, erased != nil || !mentionsGeneric(element.type, generics) else {
                return nil
            }
            arguments.append(
                ClosureArgument(type: erased?.type ?? element.type.trimmedDescription, erased: erased)
            )
        }
        return arguments
    }

    /// Refuses a closure parameter with a generic parameter in it that doesn't escape, which a spy
    /// can't keep. An optional or variadic one always escapes, and an `@autoclosure` gives its
    /// closure to the spy.
    static func refuseNonescapingClosure(_ parameter: FunctionParameterSyntax, in subject: String) throws {
        let inner = onlyPart(of: parameter.type) ?? parameter.type
        guard isFunction(inner), parameter.ellipsis == nil, !isEscaping(parameter.type),
            !isInoutOrAutoclosure(parameter.type)
        else {
            return
        }
        throw closureNotKept(parameter, in: subject)
    }

    /// The refusal of a closure parameter a spy can't keep.
    static func closureNotKept(_ parameter: FunctionParameterSyntax, in subject: String) -> UnderstudyError {
        let name = parameter.secondName ?? parameter.firstName
        return UnderstudyError(
            "\(subject) takes '\(name.text)', a closure its spy can't keep; "
                + "make it @escaping or write it by hand",
            at: name
        )
    }
}

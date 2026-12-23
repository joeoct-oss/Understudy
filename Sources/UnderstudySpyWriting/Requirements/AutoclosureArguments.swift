//
//  AutoclosureArguments.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// An `@autoclosure` argument, which the body evaluates once, before it records the call, so
    /// the spy keeps its value like any other argument.
    struct AutoclosureArgument {
        /// The type of the value the closure gives, which the spy records.
        let valueType: TypeSyntax
        /// The error type the closure's typed `throws` names; `nil` for any other.
        let typedError: String?
        /// Whether evaluating it throws, so the body passes its error on.
        let throwsError: Bool
        /// Whether evaluating it is async.
        let isAsync: Bool

        /// What the body writes before the closure's call, such as `try await `.
        var effects: String {
            (throwsError ? "try " : "") + (isAsync ? "await " : "")
        }

        /// Reads a parameter; `nil` when it isn't an `@autoclosure`. Refuses one whose closure type
        /// is a name, since the macros can't see the type of its value.
        init?(_ parameter: FunctionParameterSyntax, generics: [String: String], in subject: String) throws {
            guard let attributed = parameter.type.as(AttributedTypeSyntax.self),
                attributed.attributes.contains(where: isAutoclosure)
            else {
                return nil
            }
            guard let closure = withoutParentheses(attributed.baseType).as(FunctionTypeSyntax.self) else {
                throw UnderstudyError(
                    "\(subject) takes an autoclosure whose type is a name; write the type out or write it by hand",
                    at: parameter
                )
            }
            valueType = closure.returnClause.type
            throwsError = isThrowingFunction(TypeSyntax(closure), generics: generics)
            let thrown = closure.effectSpecifiers?.throwsClause?.type
            typedError = throwsError ? thrown.map(FunctionRequirement.plainName(of:)) : nil
            isAsync = closure.effectSpecifiers?.asyncSpecifier != nil
        }
    }

    /// Whether an attribute is `@autoclosure`.
    static func isAutoclosure(_ attribute: AttributeListSyntax.Element) -> Bool {
        attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "autoclosure"
    }

    /// Refuses an autoclosure with an effect the requirement doesn't have: its spy evaluates the
    /// closure, so it must be able to await it and to pass its error on, as the same type when the
    /// requirement's `throws` is typed.
    static func refuseUnmatchedAutoclosure(
        among parameters: [(Parameter, FunctionParameterSyntax)],
        effects: Effects,
        in subject: String
    ) throws {
        for (parameter, syntax) in parameters {
            guard let autoclosure = parameter.autoclosure else {
                continue
            }
            if autoclosure.isAsync, !effects.isAsync {
                throw UnderstudyError(
                    "\(subject) takes an async autoclosure and isn't async, so its spy can't evaluate it; "
                        + "write its double by hand",
                    at: syntax
                )
            }
            if autoclosure.throwsError, !effects.isRethrows, !effects.passOnError(of: autoclosure) {
                throw UnderstudyError(
                    "\(subject) takes an autoclosure that throws an error it can't throw itself, so its spy "
                        + "can't pass that error on; write its double by hand",
                    at: syntax
                )
            }
        }
    }

    /// A type's text without parentheses around it or backticks in it: `Failure` for
    /// `` (`Failure`) ``.
    static func plainName(of type: TypeSyntax) -> String {
        unescaped(withoutParentheses(type).trimmedDescription)
    }
}

extension FunctionRequirement.Effects {
    /// Whether a function with these effects can throw what evaluating `autoclosure` throws: it
    /// throws any error, or the same type. A generic parameter is a type of its own, even one
    /// named `Error`.
    func passOnError(of autoclosure: FunctionRequirement.AutoclosureArgument) -> Bool {
        guard let plainError, thrownGeneric != nil || !Self.untypedErrors.contains(plainError) else {
            return throwsError
        }
        return plainError == autoclosure.typedError
    }
}

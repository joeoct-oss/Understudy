//
//  FunctionSignature.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftDiagnostics
import SwiftSyntax

extension FunctionRequirement {
    /// What a function's signature says it does besides answering: whether it is async, and
    /// whether and what it throws.
    struct Effects {
        /// The ways to write a typed `throws` that is a plain `throws`, as
        /// ``FunctionRequirement/spelling(of:)`` gives them.
        static let untypedErrors = ["any Error", "Error", "any Swift . Error", "Swift . Error"]
        /// The ways to write a typed `throws` that throws nothing, as
        /// ``FunctionRequirement/spelling(of:)`` gives them.
        static let neverErrors = ["Never", "Swift . Never"]

        /// Whether it throws.
        let throwsError: Bool
        /// The error type a typed `throws` names; `nil` for a plain `throws` or none.
        let typedError: String?
        /// ``typedError`` as ``FunctionRequirement/spelling(of:)`` gives it, to compare it with
        /// another type's: `LogError` for `throws((LogError))`.
        let plainError: String?
        /// The generic parameter a typed `throws` names, such as `Failure` for `throws(Failure)`
        /// with `<Failure: Error>`; `nil` when it names none.
        let thrownGeneric: String?
        /// Whether it is async.
        let isAsync: Bool
        /// Whether it is `rethrows`: its spy never throws, and never calls the closures it is
        /// given.
        let isRethrows: Bool

        /// Reads the effects of `signature`, the signature of `name`, or explains why a spy can't
        /// have them: a `throws` of a type that holds one of its generic parameters without being
        /// it.
        init(
            of signature: FunctionSignatureSyntax,
            named name: TokenSyntax,
            generics: [String: String],
            in subject: String
        ) throws {
            let effects = signature.effectSpecifiers
            try self.init(
                throwsClause: effects?.throwsClause,
                isAsync: effects?.asyncSpecifier != nil,
                named: name,
                generics: generics,
                in: subject
            )
            if typedError != nil {
                try Self.refuseSwiftParameter(in: signature.parameterClause.parameters, subject: subject)
            }
            if isRethrows {
                let parameters = signature.parameterClause.parameters
                try FunctionRequirement.refuseHiddenRethrownClosure(
                    in: parameters,
                    named: name,
                    generics: generics,
                    subject: subject
                )
            }
        }

        /// Reads the effects of a subscript's `get`: its `async` and `throws`. swift-syntax never
        /// parses `rethrows` as an accessor's effect, so none reaches here. `name` is where errors
        /// point.
        init(ofAccessor effects: AccessorEffectSpecifiersSyntax?, named name: TokenSyntax, in subject: String) throws {
            // A subscript can't be generic, so it throws none of its generic parameters.
            let noGenerics: [String: String] = [:]
            try self.init(
                throwsClause: effects?.throwsClause,
                isAsync: effects?.asyncSpecifier != nil,
                named: name,
                generics: noGenerics,
                in: subject
            )
        }

        /// Reads a `throws` clause and whether there is an `async`, or explains why a spy can't
        /// have them.
        private init(
            throwsClause: ThrowsClauseSyntax?,
            isAsync: Bool,
            named name: TokenSyntax,
            generics: [String: String],
            in subject: String
        ) throws {
            // A `rethrows` function throws only what a closure it was given throws. Its spy never
            // calls that closure, so it never throws.
            isRethrows = throwsClause?.throwsSpecifier.tokenKind == .keyword(.rethrows)
            let thrown = throwsClause?.type
            let thrownName = thrown.map(FunctionRequirement.withoutParentheses).map(FunctionRequirement.oneLine)
            // A generic parameter on its own is thrown as the type the caller chose, as a concrete
            // typed `throws` is; one inside another type, such as `Wrapped<Failure>`, can't be.
            // Names are matched without backticks, so `Failure` and `` `Failure` `` are one name;
            // a member such as `Errors.Failure` or a label such as `(Failure: Int)` is not the
            // generic.
            if let thrownName, let generic = FunctionRequirement.generic(named: thrownName, in: generics) {
                if let thrown {
                    try Self.refuseSwiftGeneric(in: generics, thrown: thrown, subject: subject)
                }
                thrownGeneric = generic
            } else {
                thrownGeneric = nil
                if let thrown,
                    let name = thrown.tokens(viewMode: .sourceAccurate).first(where: { token in
                        FunctionRequirement.generic(named: token.text, in: generics) != nil
                            && FunctionRequirement.startsTypeLookup(token)
                    })
                {
                    throw UnderstudyError(
                        "\(subject) throws its generic parameter '\(name.text)' inside another type; "
                            + "write its double by hand",
                        at: thrown
                    )
                }
            }
            // `throws(Never)` throws nothing, and `throws(any Error)` is a plain `throws`; a
            // generic parameter names its own error type, even one spelled `Never` or `Error`.
            let isGeneric = thrownGeneric != nil
            let thrownSpelling = thrown.map(FunctionRequirement.spelling(of:)) ?? ""
            throwsError =
                throwsClause != nil && !isRethrows
                && (isGeneric || !Self.neverErrors.contains(thrownSpelling))
            if throwsError, let thrownName, isGeneric || !Self.untypedErrors.contains(thrownSpelling) {
                typedError = thrownName
                plainError = thrownSpelling
            } else {
                typedError = nil
                plainError = nil
            }
            if typedError != nil, let thrown {
                try Self.refuseCaughtErrorName(in: thrown, subject: subject)
            }
            self.isAsync = isAsync
        }

        /// Refuses a function that throws a generic parameter while one of its generic parameters
        /// is named `Swift`: the spy writes `Swift.type(of:)`, `Swift.fatalError` and `Swift.Void`
        /// where every generic parameter is in scope, so that one would hide the module.
        private static func refuseSwiftGeneric(
            in generics: [String: String],
            thrown: TypeSyntax,
            subject: String
        ) throws {
            if generics.keys.contains(where: { key in FunctionRequirement.unescaped(key) == "Swift" }) {
                throw UnderstudyError(
                    "\(subject) has a generic parameter named 'Swift', a module its spy uses; rename it",
                    at: thrown
                )
            }
        }

        /// Refuses a requirement with a typed `throws` that takes a parameter named `Swift`: its
        /// spy's stop message calls `Swift.type(of:)` and `Swift.fatalError` where the parameters
        /// are in scope, so that one would hide the module. A label alone, as in
        /// `Swift value: Int`, names no value and is fine.
        static func refuseSwiftParameter(in parameters: FunctionParameterListSyntax, subject: String) throws {
            let named = parameters.lazy.map { parameter in parameter.secondName ?? parameter.firstName }
                .first { name in FunctionRequirement.unescaped(name.text) == "Swift" }
            if let named {
                throw UnderstudyError(
                    "\(subject) has a parameter named 'Swift', a module its spy uses; rename it",
                    at: named
                )
            }
        }

        /// Refuses a thrown type that starts a lookup with the name a spy catches a wrong-typed
        /// error as, `understudyCaughtError.Failure` or a generic argument of that name: the stop
        /// message names the type inside that `catch`, where the name means the caught error.
        /// After a dot, as in `Errors.understudyCaughtError`, the name is a member, and before a
        /// colon after `(`, `,` or `_`, as in `(understudyCaughtError: Int)` or
        /// `(_ understudyCaughtError: Int) -> Void`, a label; both are fine. A dictionary key,
        /// `[understudyCaughtError: Int]`, is a type and is refused.
        private static func refuseCaughtErrorName(in thrown: TypeSyntax, subject: String) throws {
            let named = thrown.tokens(viewMode: .sourceAccurate).first { token in
                FunctionRequirement.unescaped(token.text) == GeneratedName.caughtError
                    && FunctionRequirement.startsTypeLookup(token)
            }
            if let named {
                throw UnderstudyError(
                    "\(subject) throws a type that names '\(GeneratedName.caughtError)', a name its spy uses; "
                        + "rename it",
                    at: named
                )
            }
        }
    }

    /// What a function returns, as its spy answers it.
    struct Returned {
        /// The spy's output type.
        let output: String
        /// How the answer turns back into the type the caller asks for, when it returns a type with
        /// a generic parameter in it.
        let erased: Erased?
        /// Whether it returns nothing.
        let isNothing: Bool
        /// Whether it returns an optional.
        let isOptional: Bool
        /// Whether the answer is a closure.
        let isFunction: Bool

        /// Reads `returnType`, or explains why a spy can't answer it: an opaque type, or a type
        /// that holds a generic parameter the spy can't record. `name` is where errors point.
        init(
            _ returnType: TypeSyntax?,
            generics: [String: String],
            in subject: String,
            at name: TokenSyntax
        ) throws {
            guard let returnType else {
                self.init(output: GeneratedName.void, isNothing: true)
                return
            }
            // `(Value?)` is `Value?`, so its spy starts at `nil` too.
            if let only = FunctionRequirement.onlyPart(of: returnType),
                FunctionRequirement.mentionsGeneric(returnType, generics)
            {
                try self.init(only, generics: generics, in: subject, at: name)
                return
            }
            // `T!` is an optional too, so a spy answers it as it answers `T?`.
            let unwrapped =
                returnType.as(OptionalTypeSyntax.self)?.wrappedType
                ?? returnType.as(ImplicitlyUnwrappedOptionalTypeSyntax.self)?.wrappedType ?? returnType
            if let erased = FunctionRequirement.erased(unwrapped, generics: generics, keepingClosures: false) {
                // A protocol's spy answers a set as `Set<AnyHashable>`, with no constraint; a
                // class's forwarder still keeps it, so `refuseForwardedConstraint()` refuses it
                // there.
                try FunctionRequirement.refuseConstraints(of: erased, near: returnType, generics: generics, in: subject)
                let optional =
                    returnType.is(OptionalTypeSyntax.self) || returnType.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
                self.init(
                    output: optional ? "(\(erased.type))?" : erased.type,
                    erased: erased,
                    isOptional: optional
                )
                return
            }
            try FunctionRequirement.refuseNested(returnType, generics: generics, in: subject)
            // A spy can't store `T!`, a spelling only a declaration takes, so it answers `T?`.
            let text =
                returnType.as(ImplicitlyUnwrappedOptionalTypeSyntax.self).map { unwrapped in
                    "\(unwrapped.wrappedType.trimmedDescription)?"
                } ?? returnType.trimmedDescription
            if returnType.is(SomeOrAnyTypeSyntax.self), text.hasPrefix("some ") {
                throw UnderstudyError("\(subject) returns an opaque type; write its double by hand", at: name)
            }
            self.init(
                output: text,
                isNothing: text == "Void" || text == "()",
                isOptional: FunctionRequirement.isOptional(returnType),
                isFunction: FunctionRequirement.isFunction(returnType)
            )
        }

        /// A return with the values given, the others left as nothing special.
        private init(
            output: String,
            erased: Erased? = nil,
            isNothing: Bool = false,
            isOptional: Bool = false,
            isFunction: Bool = false
        ) {
            self.output = output
            self.erased = erased
            self.isNothing = isNothing
            self.isOptional = isOptional
            self.isFunction = isFunction
        }
    }

    /// Whether `declaration` is `static` or `class`. Refuses a `mutating` one, which only a
    /// value type can have, and an operator, whose name can't name its spy.
    static func isStatic(_ declaration: FunctionDeclSyntax, in subject: String) throws -> Bool {
        switch declaration.name.tokenKind {
        case .binaryOperator, .prefixOperator, .postfixOperator:
            // The spy and its forwarder are named after the requirement; an operator's name
            // can't name them.
            throw UnderstudyError("\(subject) is an operator; write its double by hand", at: declaration.name)
        default:
            break
        }
        let modifiers = declaration.modifiers.map(\.name.text)
        if modifiers.contains("mutating") {
            throw UnderstudyError(
                "\(subject) is mutating; @GenerateSpies writes classes and actors",
                at: declaration.name
            )
        }
        return modifiers.contains("static") || modifiers.contains("class")
    }

    /// One parameter as the spy records it. Refuses one with no name, with a fix-it that adds one.
    static func parameter(
        _ parameter: FunctionParameterSyntax,
        generics: [String: String],
        in subject: String
    ) throws -> Parameter {
        let name = (parameter.secondName ?? parameter.firstName).text
        guard name != "_" else {
            throw UnderstudyError(
                "\(subject) has a parameter with no name; name it",
                at: parameter,
                fixIt: .replace(
                    message: UnderstudyFixIt("Add a name"),
                    oldNode: parameter,
                    newNode: named(parameter)
                )
            )
        }
        let escapes =
            parameter.type.as(AttributedTypeSyntax.self)?.attributes.contains { attribute in
                attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "escaping"
            } ?? false
        let autoclosure = try AutoclosureArgument(parameter, generics: generics, in: subject)
        let stored = try storedType(of: parameter, generics: generics, in: subject)
        return Parameter(
            name: name,
            type: stored.type,
            erased: stored.erased,
            escapes: autoclosure.map { closure in isFunction(closure.valueType) } ?? escapes,
            inoutArgument: try InoutArgument(parameter, generics: generics, in: subject),
            autoclosure: autoclosure
        )
    }
}

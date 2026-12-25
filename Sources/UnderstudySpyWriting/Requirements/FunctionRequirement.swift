//
//  FunctionRequirement.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftDiagnostics
import SwiftSyntax

/// One function requirement a double stands in for, read from its declaration.
///
/// - `SpiedMember`: the macros write its spy and body like any other requirement's, and a
///   forwarder to its spy in a class that marks it `@Spied`.
struct FunctionRequirement: SpiedMember {
    /// One parameter: the name the body uses and the type the spy records.
    struct Parameter {
        /// The name the body passes it by.
        let name: String
        /// The type the spy records it as.
        let type: String
        /// How the body turns it into ``type`` when it has a generic parameter in it; `nil` when
        /// it hasn't, or the body has already done so.
        let erased: Erased?
        /// Whether the forwarder must take it `@escaping` to pass it on: the requirement takes it
        /// so, or it is an autoclosure whose value is a closure.
        let escapes: Bool
        /// How the body writes it back to its caller; `nil` when it isn't `inout`.
        let inoutArgument: InoutArgument?
        /// How the body evaluates it; `nil` when it isn't an `@autoclosure`, or is one the body
        /// has already evaluated.
        let autoclosure: AutoclosureArgument?

        /// The parameter as a class's forwarder takes it: an autoclosure's value in its place, and
        /// in the type the spy records, unless the forwarder takes it as written.
        var evaluated: Self {
            Self(
                name: name,
                type: type,
                erased: isForwardedAsWritten ? erased : nil,
                escapes: escapes,
                inoutArgument: inoutArgument,
                autoclosure: nil
            )
        }

        /// The name as the body reads its value, in backticks when it is a keyword:
        /// `func run(return: Int)` passes `` `return` ``.
        var reference: String {
            valueReference(to: name)
        }
    }

    /// The requirement as written.
    let declaration: FunctionDeclSyntax
    /// Whether it is `static` or `class`.
    let isStatic: Bool
    /// The argument labels, `_` for none, which tell overloads' spies apart.
    let labels: [String]
    /// The labels of the arguments the spy records, which its forwarder takes.
    let recordedLabels: [String]
    /// Its parameters, as the spy records them.
    let parameters: [Parameter]
    /// Whether it throws, so its spy is a `ThrowingSpy`.
    let throwsError: Bool
    /// The error type a typed `throws` names, such as `AuthError`, which the body rethrows the
    /// spy's error as; `nil` for a plain `throws`, `throws(any Error)` or no `throws`.
    let typedError: String?
    /// The generic parameter a typed `throws` names, such as `Failure` for `throws(Failure)` with
    /// `<Failure: Error>`, which the forwarder keeps generic; `nil` when it names none.
    let thrownGeneric: String?
    /// Whether it is async, so the body goes through `respond(to:)`.
    let isAsync: Bool
    /// The names of the throwing closures a `rethrows` requirement takes, which its spy neither
    /// records nor calls; empty for any other requirement.
    let rethrownClosures: [String]
    /// The argument labels of those closures, which tell the forwarders of overloads apart.
    let rethrownLabels: [String]
    /// The type the spy answers with.
    let output: String
    /// The return type as written, which ``obviousAnswer`` reads; `nil` when it returns nothing.
    let returnType: TypeSyntax?
    /// The type of the list of the spy's stream feeds, when it returns a stream a test can feed.
    let streamFeedsType: String?
    /// Whether it returns nothing, so the spy answers `()`.
    let returnsNothing: Bool
    /// Whether it returns an optional, so the spy can start with `nil`.
    let returnsOptional: Bool
    /// Whether the answer is a closure, which the double's initializer must take `@escaping`.
    let returnsFunction: Bool
    /// How the body turns the answer back into the type the caller asks for when the requirement
    /// returns a generic parameter, or a container of one, such as `T` or `[T]` (`T` for `T?`);
    /// `nil` when it returns none. The forwarder keeps the generic parameter in it.
    let returnedErased: Erased?

    /// The spy's input type: nothing, the one parameter's type, or a labelled tuple of them all.
    var input: String {
        parameters.recordedType
    }

    /// The spy's type.
    var spyType: String {
        let kind = throwsError ? GeneratedName.throwingSpy : GeneratedName.spy
        return "\(kind)<\(input), \(output)>"
    }

    /// The function's name.
    var nameToken: TokenSyntax {
        declaration.name
    }

    /// An answer is needed unless it returns nothing or an optional.
    var needsAnswer: Bool {
        !returnsNothing && !returnsOptional
    }

    /// `()` when it returns nothing, otherwise `nil`.
    var defaultAnswer: String {
        returnsNothing ? "()" : "nil"
    }

    /// The output, `@escaping` when it is a closure, and optional when it is a stream a test can
    /// feed, which a test needn't pass.
    var answerType: String {
        (returnsFunction ? "@escaping " : "") + output + (streamFeedsType == nil ? "" : "?")
    }

    /// The obvious value of the return type, when it has one, and `nil` for a stream a test can
    /// feed: each call then gets a feed's stream.
    var obviousAnswer: String? {
        streamFeedsType == nil ? returnType.flatMap(obviousDefault(of:)) : "nil"
    }

    /// The parameters of the forwarder, with the requirement's labels and the spy's types. When
    /// it throws a generic parameter, a last one takes that parameter's type, so the forwarder
    /// throws the type the caller chose.
    var forwarderParameters: String {
        let written = zip(recordedLabels, parameters).map { label, parameter in
            let names = label == parameter.name ? label : "\(label) \(parameter.name)"
            if let inoutArgument = parameter.inoutArgument {
                return "\(names): inout \(inoutArgument.type)"
            }
            let escaping = parameter.escapes ? "@escaping " : ""
            let type = parameter.isForwardedAsWritten ? parameter.erased?.written : nil
            return "\(names): \(escaping)\(type ?? parameter.type)"
        }
        let thrown = thrownGeneric.map { generic in "_ _: \(generic).Type" }
        return (written + [thrown].compactMap(\.self)).joined(separator: ", ")
    }

    /// The arguments the requirement's body passes to its forwarder, with the type it throws last
    /// when that is a generic parameter.
    var forwarderArguments: String {
        let written = zip(recordedLabels, parameters).map { label, parameter in
            label == "_" ? parameter.forwardedValue : "\(label): \(parameter.forwardedValue)"
        }
        let thrown = thrownGeneric.map { generic in "\(generic).self" }
        return (written + [thrown].compactMap(\.self)).joined(separator: ", ")
    }

    /// The lines of the comment on a `rethrows` requirement's generated code, which say what its
    /// spy doesn't do; none for any other requirement.
    var rethrowsNote: [String] {
        guard !rethrownClosures.isEmpty else {
            return []
        }
        let closures = rethrownClosures.map { name in "`\(name)`" }.joined(separator: " or ")
        let evaluated = parameters.filter { parameter in parameter.autoclosure?.throwsError == true }
            .map { parameter in "`\(parameter.name)`" }.joined(separator: " or ")
        let thrown = evaluated.isEmpty ? "it never throws" : "it throws only what \(evaluated) throws"
        return [
            "Written by `@GenerateSpies`: records the other arguments and gives the scripted answer,",
            "but never calls \(closures), so \(thrown).",
        ]
    }

    /// The generic parameters a class's forwarder keeps: those it returns, the one it throws and
    /// those its `inout` parameters and its closures take. The others reach the spy as their `any`
    /// type, which the forwarder takes.
    var forwardedGenerics: [String] {
        (returnedErased?.parameters ?? []) + [thrownGeneric].compactMap(\.self)
            + parameters.filter(\.isForwardedAsWritten).flatMap { parameter in parameter.erased?.parameters ?? [] }
    }

    /// Reads a requirement, or explains why it can't be written.
    init(_ declaration: FunctionDeclSyntax) throws {
        self.declaration = declaration
        let subject = "'\(declaration.name.text)'"
        let generics = try Self.erasedGenerics(of: declaration, in: subject)
        isStatic = try Self.isStatic(declaration, in: subject)
        let effects = try Effects(
            of: declaration.signature,
            named: declaration.name,
            generics: generics,
            in: subject
        )
        throwsError = effects.throwsError
        typedError = effects.typedError
        thrownGeneric = effects.thrownGeneric
        isAsync = effects.isAsync
        let parameterList = declaration.signature.parameterClause.parameters
        try Self.refuseThrownGenericClashes(thrownGeneric, of: declaration, generics: generics, in: subject)
        // A `rethrows` requirement's throwing closures are neither recorded nor called: a spy
        // can't keep a closure that doesn't escape, and doesn't know how to call it.
        let written = Array(parameterList)
        let isRethrown = { (parameter: FunctionParameterSyntax) in
            effects.isRethrows && Self.isThrowingFunction(parameter.type, generics: generics)
        }
        let rethrown = written.filter(isRethrown)
        let recorded = written.filter { parameter in !isRethrown(parameter) }
        rethrownClosures = rethrown.map { parameter in (parameter.secondName ?? parameter.firstName).text }
        rethrownLabels = rethrown.map(\.firstName.text)
        labels = written.map(\.firstName.text)
        recordedLabels = recorded.map(\.firstName.text)
        parameters = try recorded.map { parameter in
            try Self.parameter(parameter, generics: generics, in: subject)
        }
        let recordedParameters = Array(zip(parameters, recorded))
        try Self.refuseUnmatchedAutoclosure(among: recordedParameters, effects: effects, in: subject)
        returnType = declaration.signature.returnClause?.type
        let returned = try Returned(returnType, generics: generics, in: subject, at: declaration.name)
        output = returned.output
        returnedErased = returned.erased
        try Self.refuseSwiftNames(returning: returned.erased, parameters, of: declaration, generics: generics)
        streamFeedsType = returnType.flatMap(Self.streamFeedsType(for:))
        returnsNothing = returned.isNothing
        returnsOptional = returned.isOptional
        returnsFunction = returned.isFunction
    }

    /// Refuses a thrown generic parameter whose constraint names another generic parameter, which a
    /// class's forwarder would keep without it, and a parameter named like it: a class's body
    /// passes `Failure.self` to its forwarder, which a parameter named `Failure` would hide,
    /// backticks or not.
    private static func refuseThrownGenericClashes(
        _ thrownGeneric: String?,
        of declaration: FunctionDeclSyntax,
        generics: [String: String],
        in subject: String
    ) throws {
        guard let thrownGeneric else {
            return
        }
        try refuseConstraintNamingGeneric(thrownGeneric, near: declaration.name, generics: generics, in: subject)
        let parameterList = declaration.signature.parameterClause.parameters
        if let shadowing = parameterList.first(where: { parameter in
            unescaped((parameter.secondName ?? parameter.firstName).text) == unescaped(thrownGeneric)
        }) {
            let name = shadowing.secondName ?? shadowing.firstName
            let message =
                "\(subject) has a parameter named '\(thrownGeneric)', like the error type it throws; rename it"
            throw UnderstudyError(message, at: name)
        }
    }

    /// Refuses a requirement that returns a generic parameter, or takes one `inout` or in a
    /// closure, while a parameter or a generic parameter is named `Swift`: its body casts the value
    /// back and stops the test with `Swift.type(of:)` and `Swift.fatalError` where both are in
    /// scope, so that one would hide the module. This covers a `rethrows` requirement's closures
    /// too, which the spy keeps in its declaration though it neither records nor calls them.
    private static func refuseSwiftNames(
        returning returnedErased: Erased?,
        _ parameters: [Parameter],
        of declaration: FunctionDeclSyntax,
        generics: [String: String]
    ) throws {
        let turnsGenericBack = parameters.contains { parameter in
            parameter.isForwardedAsWritten && parameter.erased != nil
        }
        guard returnedErased != nil || turnsGenericBack else {
            return
        }
        let subject = "'\(declaration.name.text)'"
        try Effects.refuseSwiftParameter(in: declaration.signature.parameterClause.parameters, subject: subject)
        if generics.keys.contains(where: { key in unescaped(key) == "Swift" }) {
            let returned = declaration.signature.returnClause.map { clause in Syntax(clause.type) }
            throw UnderstudyError(
                "\(subject) has a generic parameter named 'Swift', a module its spy uses; rename it",
                at: returnedErased == nil ? Syntax(declaration.name) : returned
            )
        }
    }

    /// Whether a type is optional: `T?`, `T!` or `Optional<T>`, so `nil` is a fine first answer.
    static func isOptional(_ type: TypeSyntax) -> Bool {
        type.is(OptionalTypeSyntax.self)
            || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
            || type.trimmedDescription.hasPrefix("Optional<")
    }

    /// `statements`, which call `spy`, with the spy's error rethrown as `typedError`, the type a
    /// typed `throws` names; as they are when there is none. A wrong-typed error stops the test,
    /// naming the spy and both types.
    static func rethrowing(_ statements: String, as typedError: String?, from spy: String) -> String {
        guard let typedError else {
            return statements
        }
        let wrongType =
            "\(GeneratedName.fatalError)(\"@GenerateSpies: \(spy) threw "
            + "\\(Swift.type(of: \(GeneratedName.caughtError))), not \\((\(typedError)).self)\")"
        return """
            do {
            \(statements)
            } catch let error as \(typedError) {
            throw error
            } catch let \(GeneratedName.caughtError) {
            \(wrongType)
            }
            """
    }

    /// Refuses a generic parameter the forwarder keeps whose constraint names another generic
    /// parameter, for a class's or an actor's `@Spied` function: its forwarder keeps the parameter
    /// with its constraint, and drops the other. A protocol's spy records and answers a set with no
    /// constraint, so only the class form calls this.
    func refuseForwardedConstraint() throws {
        let subject = "'\(declaration.name.text)'"
        for kept in forwardedGenerics {
            let generics = try Self.erasedGenerics(of: declaration, in: subject)
            try Self.refuseConstraintNamingGeneric(kept, near: declaration.name, generics: generics, in: subject)
        }
    }

    /// The statements that call `spy` and return its answer, cast back to the generic parameter
    /// the requirement returns, with the spy's error rethrown as the typed `throws` names. A
    /// wrong-typed answer or error stops the test, naming the spy and both types. `isForwarded`
    /// says that the body is a class's forwarder's, which takes the values of autoclosures.
    func body(on spy: String, isForwarded: Bool = false) -> String {
        let arguments = isForwarded ? parameters.map(\.evaluated) : parameters
        let answer = answer(on: spy, passing: arguments)
        return arguments.writingBack(from: spy) + Self.rethrowing(answer, as: typedError, from: spy)
    }

    /// The statements that call `spy` and return its answer, cast back to the generic parameter
    /// the requirement returns. A wrong-typed answer stops the test, naming the spy and both types.
    private func answer(on spy: String, passing arguments: [Parameter]) -> String {
        let call = call(on: spy, passing: arguments)
        guard let erased = returnedErased else {
            return "return " + call
        }
        let answer = "__understudy_answer"
        let stopping = { (value: String, type: String) in
            "\(GeneratedName.fatalError)(\"@GenerateSpies: \(spy) answered "
                + "\\(Swift.type(of: \(value))), not \\((\(type)).self)\")"
        }
        let fetch =
            returnsOptional
            ? "guard let \(answer) = \(call) else {\nreturn nil\n}"
            : "let \(answer) = \(call)"
        if let restored = erased.restoring(answer, stopping: stopping) {
            return "\(fetch)\nreturn \(restored)"
        }
        return """
            \(fetch)
            guard let typed = \(answer) as? \(erased.written) else {
            \(stopping(answer, erased.written))
            }
            return typed
            """
    }

    /// The call that records the input and gives the answer: through `respond(to:)` when the
    /// requirement is async, so the test can hold the call.
    private func call(on spy: String, passing arguments: [Parameter]) -> String {
        arguments.call(on: "self", spy: spy, attempt: throwsError ? "try " : "", isAsync: isAsync)
    }
}

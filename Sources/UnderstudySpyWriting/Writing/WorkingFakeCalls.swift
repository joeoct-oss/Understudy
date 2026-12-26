//
//  WorkingFakeCalls.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// The bodies of a spy that may stand in front of a working fake: each asks its spy for a scripted
/// answer first, and calls the fake with the caller's own arguments when there is none.
extension FunctionRequirement {
    /// What a `rethrows` requirement's note adds when an unscripted call can go to a working fake.
    var forwardedRethrowsNote: [String] {
        rethrownClosures.isEmpty ? [] : ["A working fake behind it gets the closure with each unscripted call."]
    }

    /// The caller's own arguments, closures of a `rethrows` requirement included, with the
    /// requirement's labels.
    private var fakeArguments: String {
        arguments(evaluatingAutoclosures: false)
    }

    /// What the body writes before its call to the fake, such as `try await `.
    var fakeEffects: String {
        (throwsError || !rethrownClosures.isEmpty ? "try " : "") + (isAsync ? "await " : "")
    }

    /// The call a `@Spied` body makes to a class's forwarder that is a copy of the function: with
    /// the caller's own arguments, each autoclosure in one of its own.
    var copiedForwarderCall: String {
        "\(forwarderName)(\(arguments(evaluatingAutoclosures: true)))"
    }

    /// The caller's own arguments, with the requirement's labels.
    private func arguments(evaluatingAutoclosures: Bool) -> String {
        let closures = Dictionary(
            parameters.map { parameter in (parameter.name, parameter.autoclosure) },
            uniquingKeysWith: { first, _ in first }
        )
        return declaration.signature.parameterClause.parameters.map { parameter in
            let label = parameter.firstName.text
            let specifiers = parameter.type.as(AttributedTypeSyntax.self)?.specifiers ?? []
            let name = valueReference(to: (parameter.secondName ?? parameter.firstName).text)
            let closure = closures[(parameter.secondName ?? parameter.firstName).text] ?? nil
            let isEvaluated = evaluatingAutoclosures && closure != nil
            let plain = isEvaluated ? "\(closure?.effects ?? "")\(name)()" : name
            let value = specifiers.contains(where: Self.isInout) ? "&" + name : plain
            return label == "_" ? value : "\(label): \(value)"
        }.joined(separator: ", ")
    }

    /// Whether the body can pass its arguments on: a variadic one arrives as an array, and Swift
    /// doesn't let a body wrap the value of a `@Sendable` autoclosure again.
    func isForwardable(underGlobalActor: Bool) -> Bool {
        !isStatic && declaration.signature.parameterClause.parameters.allSatisfy(\.isForwardable)
            && !(underGlobalActor && declaration.changesIsolation)
    }

    /// The statements that ask `spy` for a scripted answer, and call the fake `holder` holds when
    /// there is none. An autoclosure is evaluated once, and its value recorded and passed on.
    func body(on spy: String, fake holder: String) -> String {
        let evaluations = parameters.compactMap { parameter in
            parameter.autoclosure.map { closure in
                "let \(parameter.reference) = \(closure.effects)\(parameter.reference)()\n"
            }
        }
        let arguments = parameters.map(\.evaluatedInPlace)
        let attempt = throwsError ? "try " : ""
        let call = arguments.call(on: "self", spy: spy, attempt: attempt, isAsync: isAsync, askingForScript: true)
        let scripted = Self.rethrowing(scriptedAnswer(from: call, on: spy), as: typedError, from: spy)
        let writingBack = arguments.writingBack(from: spy)
        // What the spy changed goes back to the caller before the fake gets the argument.
        let asked = writingBack.isEmpty ? scripted : "do {\n\(writingBack)\(scripted)\n}"
        return evaluations.joined() + asked
            + "\nreturn \(fakeEffects)\(holder).called.\(declaration.name.text)(\(fakeArguments))"
    }

    /// The statements that return the scripted answer `call` gives, and do nothing for `nil`.
    private func scriptedAnswer(from call: String, on spy: String) -> String {
        guard !returnsNothing else {
            return "if \(call) != nil {\nreturn\n}"
        }
        let answer = GeneratedName.answer
        let unwrapped = returnsOptional && returnedErased != nil ? "guard let \(answer) else {\nreturn nil\n}\n" : ""
        return "if let \(answer) = \(call) {\n\(unwrapped)\(returning(answer, from: spy))\n}"
    }
}

extension PropertyRequirement {
    /// The getter and setter of a `@SpiedProperty` property of a class with a working fake, which
    /// go through its forwarder. The macros can't see whether the protocol lets it be set, so the
    /// compiler picks the call by the key path it can write.
    var classAccessors: [String] {
        let spy = "self." + forwarderName
        let holder = "self." + GeneratedName.storedFake
        return [
            """
            get {
            if let \(GeneratedName.answer) = \(spy).scriptedValue() {
            return \(GeneratedName.answer)
            }
            return \(holder).called.\(baseName)
            }
            """,
            """
            set {
            if \(spy).setIsForwarded(newValue) {
            \(holder).set(newValue, at: \\.\(baseName), spy: \(spy))
            }
            }
            """,
        ]
    }

    /// Whether the fake's property can be read, and written when it has a `set`, from the spy's.
    func isForwardable(underGlobalActor: Bool) -> Bool {
        !isStatic && isPlain && !(underGlobalActor && isNonisolated)
    }

    /// The getter and setter that ask `spy` first, and go to the fake `holder` holds for an
    /// unscripted get or set. Only a test can set a property the protocol gives no `set`, so later
    /// gets answer what it set.
    func accessors(spy: String, fake holder: String) -> String {
        let answer = GeneratedName.answer
        let property = "\(holder).called.\(baseName)"
        let forwardedSet = isSettable ? "\(property) = newValue" : "self.\(spy).willReturn(newValue)"
        return """
            get {
            if let \(answer) = self.\(spy).scriptedValue() {
            return \(answer)
            }
            return \(property)
            }
            set {
            if self.\(spy).setIsForwarded(newValue) {
            \(forwardedSet)
            }
            }
            """
    }
}

extension SubscriptRequirement {
    /// The caller's own indices. A subscript's index has a label only when it is written with two
    /// names.
    private var fakeIndices: String {
        declaration.parameterClause.parameters.map { parameter in
            let name = valueReference(to: (parameter.secondName ?? parameter.firstName).text)
            let label = parameter.secondName == nil ? "_" : parameter.firstName.text
            return label == "_" ? name : "\(label): \(name)"
        }.joined(separator: ", ")
    }

    /// Whether the fake's subscript can be read, and written when it has a `set`, from the spy's.
    func isForwardable(underGlobalActor: Bool) -> Bool {
        declaration.parameterClause.parameters.allSatisfy(\.isForwardable)
            && writtenAccessors.allSatisfy { accessor in !accessor.hasModifier }
            && !(underGlobalActor && declaration.changesIsolation)
    }

    /// The getter and setter that ask the spies first, and go to the fake `holder` holds for an
    /// unscripted get or set.
    func accessors(spy: String, fake holder: String) -> String {
        let answer = GeneratedName.answer
        let asked = "if let \(answer) = \(getCall(on: spy, askingForScript: true)) {\nreturn \(answer)\n}"
        let scripted = FunctionRequirement.rethrowing(asked, as: typedError, from: spy)
        let effects = (throwsError ? "try " : "") + (isAsync ? "await " : "")
        let specifier = getEffects.isEmpty ? "get" : "get " + getEffects
        let element = "\(holder).called[\(fakeIndices)]"
        let get = "\(specifier) {\n\(scripted)\nreturn \(effects)\(element)\n}"
        guard isSettable else {
            return get
        }
        return get + """

            set {
            if self.\(setSpyName(for: spy)).scriptedAnswer(to: \(setArgument)) == nil {
            \(element) = newValue
            }
            }
            """
    }
}

extension AccessorDeclSyntax {
    /// Whether it is a `get` or a `set` with no effects, attributes or `mutating`.
    var isPlain: Bool {
        effectSpecifiers == nil && attributes.isEmpty && !hasModifier
    }

    /// Whether it has a modifier, such as `mutating`: something between its attributes and its
    /// keyword, since swift-syntax 602 and later releases name its modifiers differently.
    var hasModifier: Bool {
        accessorSpecifier.position != attributes.endPosition
    }
}

extension FunctionParameterSyntax {
    /// Whether a body can both record the argument and pass it on.
    fileprivate var isForwardable: Bool {
        guard ellipsis == nil, let attributed = type.as(AttributedTypeSyntax.self) else {
            return ellipsis == nil
        }
        let names = attributed.attributes.compactMap { attribute in
            attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription
        }
        return !(names.contains("autoclosure") && names.contains("Sendable"))
    }
}

extension DeclSyntaxProtocol where Self: WithAttributesSyntax & WithModifiersSyntax {
    /// Whether it may leave the isolation of the type it is in: `nonisolated`, or on another actor,
    /// whose name a macro may not know as one.
    fileprivate var changesIsolation: Bool {
        attributes.mayHoldGlobalActor || modifiers.contains { modifier in modifier.name.text == "nonisolated" }
    }
}

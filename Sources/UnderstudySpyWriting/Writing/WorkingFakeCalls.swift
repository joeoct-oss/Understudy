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

    /// What the body's call to the fake does besides answering.
    var fakeEffects: FakeReach.Effects {
        FakeReach.Effects(
            throwsError: throwsError || !rethrownClosures.isEmpty,
            typedError: typedError,
            isAsync: isAsync,
            returnType: returnType.map(FakeReach.returnType(of:)) ?? GeneratedName.void
        )
    }

    /// Whether it is on its double's own actor and isn't async.
    var isOnActor: Bool {
        !isAsync && !declaration.isNonisolated
    }

    /// Whether Swift lets a body on one actor hand the call to another: its closures must be
    /// `Sendable`, so not those of a `rethrows` one, and so must the metatypes it names. Swift 6.0
    /// and 6.1 warn, in Swift 5 mode, about an `inout` argument of a call that isn't async.
    private var reachesFakesActor: Bool {
        let hasInout = parameters.contains { parameter in parameter.inoutArgument != nil }
        return rethrownClosures.isEmpty && !(hasInout && !isAsync)
            && !declaration.signature.namesUnsendableMetatype(generics: declaration.genericParameterClause)
    }

    /// The statement that returns what `callee`, a member with this function's parameters and
    /// effects, gives for the caller's own arguments, each autoclosure in one of its own.
    func returning(from callee: String) -> String {
        // The error of an autoclosure leaves through the call to a `rethrows` function, too.
        let passesErrors = parameters.contains { parameter in parameter.autoclosure?.throwsError == true }
        let attempt = fakeEffects.throwsError || passesErrors ? "try " : ""
        let call = "\(callee)(\(arguments(evaluatingAutoclosures: true)))"
        return "return " + attempt + (isAsync ? "await " : "") + call
    }

    /// The function with a body that calls `holder`'s own.
    func passedOn(to holder: String, access: String) -> String {
        written(access: access, running: returning(from: "\(holder).\(declaration.name.text)"))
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
    func isForwardable(from isolation: DoubleIsolation) -> Bool {
        guard declaration.signature.parameterClause.parameters.allSatisfy(\.isForwardable) else {
            return false
        }
        switch isolation {
        case .none:
            return true
        case .globalActor:
            return !declaration.changesIsolation
        case .ownActor:
            return !declaration.attributes.mayHoldGlobalActor && (declaration.isNonisolated || reachesFakesActor)
        }
    }

    /// The statements that ask `spy` for a scripted answer, and call `fake` when there is none.
    /// An autoclosure is evaluated once, and its value recorded and passed on.
    func body(on spy: String, fake: FakeReach) -> String {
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
        let asked = writingBack.isEmpty ? scripted : "do {\n\((writingBack + scripted).indented)\n}"
        let member = ".\(declaration.name.text)(\(fakeArguments))"
        return evaluations.joined() + asked + "\n"
            + fake.returning(member, isOnActor: isOnActor, effects: fakeEffects)
    }

    /// The statements that return the scripted answer `call` gives, and do nothing for `nil`.
    private func scriptedAnswer(from call: String, on spy: String) -> String {
        guard !returnsNothing else {
            return "if \(call) != nil {\n    return\n}"
        }
        let answer = GeneratedName.answer
        let unwrapping = "guard let \(answer) else {\n    return nil\n}\n"
        let unwrapped = returnsOptional && returnedErased != nil ? unwrapping : ""
        return "if let \(answer) = \(call) {\n\((unwrapped + returning(answer, from: spy)).indented)\n}"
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
                \(holder).set(newValue, at: \\.\(baseName), spy: \(spy))
            }
            """,
        ]
    }

    /// Whether it is on its double's own actor: its `get` isn't async when a fake gets it.
    var isOnActor: Bool {
        !isNonisolated
    }

    /// The property with accessors that read and set `holder`'s own.
    func passedOn(to holder: String, access: String) -> String {
        let member = "\(holder).\(baseName)"
        return written(access: access, accessors: "get { \(member) }\nset { \(member) = newValue }")
    }

    /// Whether the fake's property can be read, and written when it has a `set`, from the spy's.
    func isForwardable(from isolation: DoubleIsolation) -> Bool {
        isPlain && !(isolation == .globalActor && isNonisolated)
            && !(isolation == .ownActor && !isNonisolated && typeSyntax.namesUnsendableMetatype(generics: nil))
    }

    /// The getter and setter that ask `spy` first, and go to `fake` for an unscripted get or set.
    /// Only a test can set a property the protocol gives no `set`, so later gets answer what it
    /// set.
    func accessors(spy: String, fake: FakeReach) -> String {
        let answer = GeneratedName.answer
        let member = "." + baseName
        let effects = FakeReach.Effects(
            throwsError: false,
            typedError: nil,
            isAsync: false,
            returnType: FakeReach.returnType(of: typeSyntax)
        )
        let set =
            isSettable
            ? "if self.\(spy).setIsForwarded(newValue) {\n\(fake.setting(member, isOnActor: isOnActor).indented)\n}"
            : "self.\(spy).set(newValue)"
        return """
            get {
                if let \(answer) = self.\(spy).scriptedValue() {
                    return \(answer)
                }
            \(fake.returning(member, isOnActor: isOnActor, effects: effects).indented)
            }
            set {
            \(set.indented)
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

    /// Whether it is on its double's own actor and its `get` isn't async.
    var isOnActor: Bool {
        !isAsync && !declaration.isNonisolated
    }

    /// Whether Swift lets a body on one actor hand its indices to another, and the element back.
    private var reachesFakesActor: Bool {
        !declaration.parameterClause.namesUnsendableMetatype(generics: nil)
            && !declaration.returnClause.namesUnsendableMetatype(generics: nil)
    }

    /// Whether the fake's subscript can be read, and written when it has a `set`, from the spy's.
    func isForwardable(from isolation: DoubleIsolation) -> Bool {
        guard declaration.parameterClause.parameters.allSatisfy(\.isForwardable),
            writtenAccessors.allSatisfy({ accessor in !accessor.hasModifier })
        else {
            return false
        }
        switch isolation {
        case .none:
            return true
        case .globalActor:
            return !declaration.changesIsolation
        case .ownActor:
            return !declaration.attributes.mayHoldGlobalActor && (declaration.isNonisolated || reachesFakesActor)
        }
    }

    /// The subscript with accessors that read and set `holder`'s own.
    func passedOn(to holder: String, access: String) -> String {
        let element = "\(holder)[\(fakeIndices)]"
        let attempt = (throwsError ? "try " : "") + (isAsync ? "await " : "")
        let specifier = getEffects.isEmpty ? "get" : "get " + getEffects
        let set = isSettable ? "\nset { \(element) = newValue }" : ""
        return written(access: access, accessors: "\(specifier) { \(attempt)\(element) }" + set)
    }

    /// The getter and setter that ask the spies first, and go to `fake` for an unscripted get or
    /// set.
    func accessors(spy: String, fake: FakeReach) -> String {
        let answer = GeneratedName.answer
        let asked = "if let \(answer) = \(getCall(on: spy, askingForScript: true)) {\n    return \(answer)\n}"
        let scripted = FunctionRequirement.rethrowing(asked, as: typedError, from: spy)
        let effects = FakeReach.Effects(
            throwsError: throwsError,
            typedError: typedError,
            isAsync: isAsync,
            returnType: FakeReach.returnType(of: declaration.returnClause.type)
        )
        let specifier = getEffects.isEmpty ? "get" : "get " + getEffects
        let element = "[\(fakeIndices)]"
        let answered = fake.returning(element, isOnActor: isOnActor, effects: effects)
        let get = "\(specifier) {\n\((scripted + "\n" + answered).indented)\n}"
        guard isSettable else {
            return get
        }
        return get + """

            set {
                if self.\(setSpyName(for: spy)).scriptedAnswer(to: \(setArgument)) == nil {
            \(fake.setting(element, isOnActor: isOnActor).indented.indented)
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
        attributes.mayHoldGlobalActor || isNonisolated
    }

    /// Whether it is written `nonisolated`.
    fileprivate var isNonisolated: Bool {
        modifiers.contains { modifier in modifier.name.text == "nonisolated" }
    }
}

extension FakeReach {
    /// `type` as a function returns it: `T?` for the `T!` that only a requirement can write.
    fileprivate static func returnType(of type: TypeSyntax) -> String {
        type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self)
            .map { unwrapped in unwrapped.wrappedType.trimmedDescription + "?" } ?? type.trimmedDescription
    }
}

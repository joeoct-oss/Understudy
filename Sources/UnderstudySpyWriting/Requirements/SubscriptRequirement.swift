//
//  SubscriptRequirement.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// One subscript a double stands in for, read from its declaration: a subscript of a class whose
/// `get`, and maybe `set`, are marked `@Spied` with empty bodies, or a subscript requirement of a
/// protocol. Its gets go to one spy, and its sets, when it has any, to a second. A `get` that
/// throws has a `ThrowingSpy`, and an async `get` awaits its spy's answer, as a function with the
/// same effects does.
///
/// - `SpiedMember`: the macros write its spies and accessors like any other requirement's, and a
///   class that marks it `@Spied` gets a forwarder to its spies.
struct SubscriptRequirement: SpiedMember {
    /// The label of the private subscript `@GenerateSpies` writes on a class, which the `@Spied`
    /// accessors go through, so an overload reaches its own spies.
    static let forwarderLabel = "__understudy"

    /// The subscript as written.
    let declaration: SubscriptDeclSyntax
    /// Its indices, as the spy records them.
    let parameters: [FunctionRequirement.Parameter]
    /// The type the get spy answers with.
    let output: String
    /// The type of the list of the get spy's stream feeds, when it returns a stream a test can
    /// feed.
    let streamFeedsType: String?
    /// Whether it returns an optional, so the spy can start with `nil`.
    let returnsOptional: Bool
    /// Whether it returns a closure, which the initializer takes `@escaping`.
    let returnsFunction: Bool
    /// Whether it has a setter, which gets a second spy.
    let isSettable: Bool
    /// Whether its `get` throws, so the get spy is a `ThrowingSpy`.
    let throwsError: Bool
    /// The error type a typed `throws` on its `get` names, which the getter rethrows the spy's
    /// error as; `nil` for a plain `throws` or none.
    let typedError: String?
    /// Whether its `get` is async, so the getter goes through `respond(to:)` and a test can hold
    /// the get.
    let isAsync: Bool
    /// The effects of its `get` as written, such as `throws(LookupError)`; empty for none.
    let getEffects: String

    /// The `subscript` keyword, where errors point.
    var nameToken: TokenSyntax {
        declaration.subscriptKeyword
    }

    /// The indices' names, which tell overloads apart.
    var labels: [String] {
        parameters.map(\.name)
    }

    /// The accessors as written, `get` first or not.
    var writtenAccessors: AccessorDeclListSyntax {
        declaration.accessorBlock?.accessors.as(AccessorDeclListSyntax.self) ?? []
    }

    /// The get spy's input: the one index's type, or a labelled tuple of them all.
    var input: String {
        guard parameters.count > 1 else {
            return parameters.first?.type ?? GeneratedName.void
        }
        let fields = parameters.map { parameter in "\(parameter.name): \(parameter.type)" }
        return "(" + fields.joined(separator: ", ") + ")"
    }

    /// The get spy's type.
    var spyType: String {
        let kind = throwsError ? GeneratedName.throwingSpy : GeneratedName.spy
        return "\(kind)<\(input), \(output)>"
    }

    /// A spy that keeps each set as a labelled tuple of the indices and the new value.
    var setSpyType: String? {
        guard isSettable else {
            return nil
        }
        let fields = parameters.map { parameter in "\(parameter.name): \(parameter.type)" } + ["newValue: \(output)"]
        return "\(GeneratedName.spy)<(\(fields.joined(separator: ", "))), \(GeneratedName.void)>"
    }

    /// An answer is needed unless it returns an optional.
    var needsAnswer: Bool {
        !returnsOptional
    }

    /// `nil`, since only an optional subscript has no answer to ask for.
    var defaultAnswer: String {
        "nil"
    }

    /// The output, `@escaping` when it is a closure, and optional when it is a stream a test can
    /// feed, which a test needn't pass.
    var answerType: String {
        (returnsFunction ? "@escaping " : "") + output + (streamFeedsType == nil ? "" : "?")
    }

    /// The obvious value of the return type, when it has one, and `nil` for a stream a test can
    /// feed: each call then gets a feed's stream.
    var obviousAnswer: String? {
        streamFeedsType == nil ? obviousDefault(of: declaration.returnClause.type) : "nil"
    }

    /// The argument the set spy records.
    var setArgument: String {
        let indices = parameters.map { parameter in "\(parameter.name): \(parameter.reference)" }
        return "(" + (indices + ["newValue: newValue"]).joined(separator: ", ") + ")"
    }

    /// The private subscript `@GenerateSpies` wrote, called with this subscript's indices.
    var forwarderTarget: String {
        let arguments = parameters.enumerated().map { index, parameter in
            "\(index == 0 ? Self.forwarderLabel : parameter.name): \(parameter.reference)"
        }.joined(separator: ", ")
        return "self[\(arguments)]"
    }

    /// Reads a subscript, or explains why it can't be written. It has a `get`, which may be async
    /// or throw, and maybe a `set`; on a class, both marked `@Spied`, with empty bodies, unless
    /// `checkingAccessors` is false.
    init(_ declaration: SubscriptDeclSyntax, inProtocol: Bool = false, checkingAccessors: Bool = true) throws {
        self.declaration = declaration
        let subject = "'subscript'"
        let accessors = try Self.writableAccessors(
            of: declaration,
            inProtocol: inProtocol,
            checkingAccessors: checkingAccessors,
            in: subject
        )
        isSettable = accessors.contains { accessor in accessor.accessorSpecifier.tokenKind == .keyword(.set) }
        let getter = accessors.first { accessor in accessor.accessorSpecifier.tokenKind == .keyword(.get) }
        let effects = try FunctionRequirement.Effects(
            ofAccessor: getter?.effectSpecifiers,
            named: declaration.subscriptKeyword,
            in: subject
        )
        throwsError = effects.throwsError
        typedError = effects.typedError
        if typedError != nil {
            try FunctionRequirement.Effects.refuseSwiftParameter(
                in: declaration.parameterClause.parameters,
                subject: subject
            )
        }
        isAsync = effects.isAsync
        getEffects = getter?.effectSpecifiers?.trimmedDescription ?? ""
        parameters = try declaration.parameterClause.parameters.map { parameter in
            try Self.index(parameter, in: subject)
        }
        let returnType = declaration.returnClause.type
        output = returnType.trimmedDescription
        streamFeedsType = FunctionRequirement.streamFeedsType(for: returnType)
        returnsOptional = FunctionRequirement.isOptional(returnType)
        returnsFunction = FunctionRequirement.isFunction(returnType)
    }

    /// Whether an accessor is marked `@Spied` and has an empty body, which `@Spied` writes.
    private static func isSpied(_ accessor: AccessorDeclSyntax) -> Bool {
        let marked = accessor.attributes.contains { element in
            let name = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription
            return name == "Spied" || name == "Understudy.Spied"
        }
        return marked && accessor.body?.statements.isEmpty == true
    }

    /// The subscript's accessors. Refuses what a spy can't stand in for: a static or generic
    /// subscript, and, on a class, a subscript with no index or accessors without `@Spied`.
    private static func writableAccessors(
        of declaration: SubscriptDeclSyntax,
        inProtocol: Bool,
        checkingAccessors: Bool,
        in subject: String
    ) throws -> AccessorDeclListSyntax {
        let keyword = declaration.subscriptKeyword
        let modifiers = declaration.modifiers.map(\.name.text)
        if modifiers.contains("static") || modifiers.contains("class") {
            throw UnderstudyError("\(subject) is static; write its double by hand", at: keyword)
        }
        if declaration.genericParameterClause != nil || declaration.genericWhereClause != nil {
            throw UnderstudyError("\(subject) is generic; write its double by hand", at: keyword)
        }
        // A class's @Spied accessors go through a private subscript whose first index has a label
        // of its own; with no index, that subscript would be the class's own one again.
        if !inProtocol, declaration.parameterClause.parameters.isEmpty {
            throw UnderstudyError("\(subject) has no index; write its double by hand", at: keyword)
        }
        let accessors = declaration.accessorBlock?.accessors.as(AccessorDeclListSyntax.self) ?? []
        // An async or throwing `get` never comes with a `set`: Swift refuses that subscript
        // itself ("'set' accessor is not allowed on property with 'get' accessor that is 'async'
        // or 'throws'"), so the spy needs no refusal of its own.
        if !inProtocol, checkingAccessors,
            accessors.isEmpty || accessors.contains(where: { accessor in !isSpied(accessor) })
        {
            throw UnderstudyError(
                "\(subject) has @Spied accessors, so write it as { @Spied get {} @Spied set {} }, "
                    + "or { @Spied get {} } with no set",
                at: keyword
            )
        }
        return accessors
    }

    /// One index as the spy records it. Refuses an index with no name.
    private static func index(
        _ parameter: FunctionParameterSyntax,
        in subject: String
    ) throws -> FunctionRequirement.Parameter {
        let name = (parameter.secondName ?? parameter.firstName).text
        guard name != "_" else {
            throw UnderstudyError("\(subject) has an index with no name; name it", at: parameter)
        }
        // Swift allows no `inout` index either; the message comes from here, at the index.
        let specifiers = parameter.type.as(AttributedTypeSyntax.self)?.specifiers ?? []
        if specifiers.contains(where: FunctionRequirement.isInout) {
            throw UnderstudyError("\(subject) takes an inout parameter; write its double by hand", at: parameter)
        }
        // A set would evaluate the closure once more than the get before it did.
        let attributes = parameter.type.as(AttributedTypeSyntax.self)?.attributes ?? []
        if attributes.contains(where: FunctionRequirement.isAutoclosure) {
            throw UnderstudyError("\(subject) takes an autoclosure; write its double by hand", at: parameter)
        }
        // A subscript can't be generic, so no index is a generic parameter.
        let noGenerics: [String: String] = [:]
        return FunctionRequirement.Parameter(
            name: name,
            type: try FunctionRequirement.storedType(of: parameter, generics: noGenerics, in: subject).type,
            erased: nil,
            escapes: false,
            inoutArgument: nil,
            autoclosure: nil
        )
    }

    /// The call that records the indices and gives the get spy's answer: through `respond(to:)`
    /// when the `get` is async, so the test can hold the get.
    func getCall(on spy: String, askingForScript: Bool = false) -> String {
        parameters.call(
            on: "self",
            spy: spy,
            attempt: throwsError ? "try " : "",
            isAsync: isAsync,
            askingForScript: askingForScript
        )
    }

    /// The getter and setter that call the spies. The getter has the `get`'s effects, awaits the
    /// spy's answer when it is async, and rethrows the spy's error as the type a typed `throws`
    /// names.
    func accessors(spy: String) -> String {
        let statements = FunctionRequirement.rethrowing("return " + getCall(on: spy), as: typedError, from: spy)
        let specifier = getEffects.isEmpty ? "get" : "get " + getEffects
        let get = "\(specifier) {\n\(statements.indented)\n}"
        guard isSettable else {
            return get
        }
        return get + "\nset {\n    self.\(setSpyName(for: spy))(\(setArgument))\n}"
    }

    /// The private subscript a subscript's `@Spied` accessors go through on a class: it takes the
    /// indices after a first label of its own, keeps the subscript's isolation, and calls the
    /// spies, or `fake` for an unscripted get or set, with the subscript's `@available` and
    /// global actor then, which the fake's subscript has too.
    func forwarder(spy: String, fake: FakeReach?) -> DeclSyntax {
        let actors = declaration.attributes.globalActors
            .map { actor in actor.trimmedDescription + " " }
            .joined()
        let attributes = fake == nil ? actors : declaration.attributes.forCallingAFake
        let isolation =
            declaration.modifiers.first { modifier in modifier.name.text == "nonisolated" }
            .map { modifier in modifier.trimmedDescription + " " } ?? ""
        let indices = parameters.enumerated().map { index, parameter in
            let label = index == 0 ? Self.forwarderLabel : parameter.name
            let escaping = parameter.escapes ? "@escaping " : ""
            return "\(label) \(parameter.name): \(escaping)\(parameter.type)"
        }.joined(separator: ", ")
        return """
            \(raw: attributes)private \(raw: isolation)subscript(\(raw: indices)) -> \(raw: output) {
            \(raw: (fake.map { holder in accessors(spy: spy, fake: holder) } ?? accessors(spy: spy)).indented)
            }
            """
    }

    /// The subscript with accessors that call the spies, for the spy class next to a protocol.
    func implementation(spy: String, access: String, fake: FakeReach?) -> String {
        let accessors = fake.map { holder in self.accessors(spy: spy, fake: holder) } ?? accessors(spy: spy)
        return written(access: access, accessors: accessors)
    }

    /// The subscript with `access` and `accessors`.
    func written(access: String, accessors: String) -> String {
        // `var` because its trivia is set below.
        var bare = declaration.with(\.accessorBlock, nil)
        bare.leadingTrivia = []
        return """
            \(bare.with(access: access, before: \.subscriptKeyword).trimmedDescription) {
            \(accessors.indented)
            }
            """
    }
}

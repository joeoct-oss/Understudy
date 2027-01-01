//
//  InitializerRequirement.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// An `init` a protocol declares. Its spy is static, since the code under test calls it before
/// any double exists, and keeps the arguments each call was given; the spy class's initializer
/// with the protocol's signature builds the double with its first answers, then calls the spy.
/// A failable `init`'s spy answers whether the call builds the double: `true`, its first answer,
/// builds it, and `false` makes the `init` give `nil`.
///
/// - `Requirement`: the macros write its spy and the spy class's initializer like any other
///   requirement's. It isn't a `SpiedMember`, since only a protocol's spy writes it.
struct InitializerRequirement: Requirement {
    /// How the spy class's initializer with the protocol's signature builds the double.
    enum Delegation {
        /// It is the double's one initializer, since the double's own would take nothing.
        case designated
        /// It calls the double's own initializer with `call`, passing every answer, so a call
        /// can never pick itself; `keyword` is `convenience ` in a class, empty in an actor.
        case delegating(call: String, keyword: String)
    }

    /// The requirement as written.
    let declaration: InitializerDeclSyntax
    /// The argument labels, `_` for none.
    let labels: [String]
    /// Its parameters, as the spy records them.
    let parameters: [FunctionRequirement.Parameter]
    /// Whether it throws, so its spy is a `ThrowingSpy` and a test can make it throw.
    let throwsError: Bool
    /// The error type a typed `throws` names, which the body rethrows the spy's error as.
    let typedError: String?
    /// Whether it is async, so the body goes through `respond(to:)`.
    let isAsync: Bool
    /// Whether it is failable, `init?` or `init!`, so its spy answers whether it builds.
    let isFailable: Bool
    /// Its `nonisolated` modifier as written, such as `nonisolated(nonsending)`, as a protocol
    /// under a global actor may declare it, so the spy's `init` keeps it, and the spy's own
    /// initializer it delegates to is `nonisolated` too.
    let nonisolatedModifier: String?
    /// How it builds the double; the protocol's spy reads the `init` again with it once it knows
    /// the double's own initializer.
    let delegation: Delegation

    /// Its spy is static, so the double's initializer never asks for an answer.
    var needsAnswer: Bool {
        false
    }

    /// Static: the code under test calls it before any double exists.
    var isStatic: Bool {
        true
    }

    /// Its spy starts answering `()`, or `true`, which builds the double, when it is failable.
    let defaultAnswer: String
    /// Its first answer, the same as `defaultAnswer`.
    let obviousAnswer: String?

    /// It answers `Void`, or `Bool` when it is failable.
    var answerType: String {
        isFailable ? GeneratedName.bool : GeneratedName.void
    }

    /// How errors name it, such as `'init(user:)'`.
    var subject: String {
        Self.subject(labels: labels)
    }

    /// The `init` keyword, which errors point at and the spy is named after.
    var nameToken: TokenSyntax {
        declaration.initKeyword
    }

    /// `Spy<Input, Void>`, or `ThrowingSpy<Input, Void>` for an `init` that throws; `Bool` in place
    /// of `Void` for a failable one.
    var spyType: String {
        let kind = throwsError ? GeneratedName.throwingSpy : GeneratedName.spy
        return "\(kind)<\(parameters.recordedType), \(answerType)>"
    }

    /// Reads an `init` that builds the double as `delegation` says, or explains why it can't be
    /// written: generic, `rethrows`, or with a parameter that has no name.
    init(_ declaration: InitializerDeclSyntax, delegation: Delegation = .designated) throws {
        self.declaration = declaration
        self.delegation = delegation
        nonisolatedModifier =
            declaration.modifiers.first { modifier in modifier.name.text == "nonisolated" }?.trimmedDescription
        let parameterList = declaration.signature.parameterClause.parameters
        labels = parameterList.map(\.firstName.text)
        let subject = Self.subject(labels: labels)
        // A generic `init` is refused below, so there are no generic parameters to erase.
        let noGenerics: [String: String] = [:]
        isFailable = declaration.optionalMark != nil
        defaultAnswer = isFailable ? "true" : "()"
        obviousAnswer = defaultAnswer
        if declaration.genericParameterClause != nil || declaration.genericWhereClause != nil {
            throw UnderstudyError("\(subject) is generic; write its double by hand", at: declaration.initKeyword)
        }
        if declaration.signature.effectSpecifiers?.throwsClause?.throwsSpecifier.tokenKind == .keyword(.rethrows) {
            throw UnderstudyError("\(subject) rethrows; write its double by hand", at: declaration.initKeyword)
        }
        let effects = try FunctionRequirement.Effects(
            of: declaration.signature,
            named: declaration.initKeyword,
            generics: noGenerics,
            in: subject
        )
        throwsError = effects.throwsError
        typedError = effects.typedError
        isAsync = effects.isAsync
        parameters = try parameterList.map { parameter in
            try FunctionRequirement.parameter(parameter, generics: noGenerics, in: subject)
        }
        try FunctionRequirement.refuseUnmatchedAutoclosure(
            among: Array(zip(parameters, parameterList)),
            effects: effects,
            in: subject
        )
    }

    /// How errors name an `init` with these labels, such as `'init(user:)'`.
    static func subject(labels: [String]) -> String {
        "'init(" + labels.map { label in label + ":" }.joined() + ")'"
    }

    /// The initializer with the protocol's signature, for the spy class written next to it.
    func implementation(spy: String, access: String, fake _: FakeReach?) -> DeclSyntax {
        let prefix =
            (access.isEmpty ? "" : access + " ") + (nonisolatedModifier.map { modifier in modifier + " " } ?? "")
        // `init?` or `init!` as written, which the signature leaves out.
        let signature = (declaration.optionalMark?.text ?? "") + declaration.signature.trimmedDescription
        guard case .delegating(let call, let keyword) = delegation else {
            return """
                /// The protocol's `init`: records the call on `\(raw: spy)`.
                \(raw: prefix)init\(raw: signature) {
                \(raw: body(on: spy).indented)
                }
                """
        }
        return """
            /// The protocol's `init`: builds the double with its first answers, then records the
            /// call on `\(raw: spy)`.
            \(raw: prefix)\(raw: keyword)init\(raw: signature) {
            \(raw: call.indented)
            \(raw: body(on: spy).indented)
            }
            """
    }

    /// The statement that records the call on the static spy, through `respond(to:)` when the
    /// `init` is async, with the spy's error rethrown as the typed `throws` names. A failable
    /// `init` gives `nil` when the spy answers `false`.
    private func body(on spy: String) -> String {
        let answer = parameters.call(on: "Self", spy: spy, attempt: throwsError ? "try " : "", isAsync: isAsync)
        let call = isFailable ? "guard \(answer) else {\n    return nil\n}" : answer
        let writingBack = parameters.writingBack(from: spy)
        guard let typedError else {
            return writingBack + call
        }
        let wrongType =
            "\(GeneratedName.fatalError)(\"@GenerateSpies: \(spy) threw "
            + "\\(Swift.type(of: \(GeneratedName.caughtError))), not \\((\(typedError)).self)\")"
        return """
            \(writingBack)do {
            \(call.indented)
            } catch let error as \(typedError) {
                throw error
            } catch let \(GeneratedName.caughtError) {
                \(wrongType)
            }
            """
    }
}

//
//  GeneratedCode.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

extension FunctionRequirement {
    /// The private function a `@Spied` function's body calls on a class: it takes the function's
    /// labels, keeps its isolation and its effects, and calls `spy`. With a `fake`, it is a copy of
    /// the function under another name, whose body has the caller's own arguments to pass on.
    func forwarder(spy: String, fake: FakeReach?) -> DeclSyntax {
        if let fake {
            return copiedForwarder(spy: spy, fake: fake)
        }
        let actors = declaration.attributes.globalActors
            .map { actor in actor.trimmedDescription + " " }
            .joined()
        let isolation =
            declaration.modifiers.first { modifier in modifier.name.text == "nonisolated" }
            .map { modifier in modifier.trimmedDescription + " " } ?? ""
        let thrown = typedError.map { error in "throws(\(error))" } ?? "throws"
        let effects = (isAsync ? " async" : "") + (throwsError ? " " + thrown : "")
        let kept = forwardedGenerics
        let keptParameters = (declaration.genericParameterClause?.parameters ?? [])
            .filter { parameter in kept.contains(parameter.name.text) }
            .map { parameter in parameter.with(\.trailingComma, nil).trimmedDescription }
        let generics = keptParameters.isEmpty ? "" : "<" + keptParameters.joined(separator: ", ") + ">"
        let returned = declaration.signature.returnClause?.type.trimmedDescription ?? GeneratedName.void
        let signature = "\(forwarderName)\(generics)(\(forwarderParameters))\(effects)"
        let kind = isStatic ? "static func" : "func"
        let note = rethrowsNote.map(GeneratedComment.documentation).joined()
        return """
            \(raw: note)\(raw: actors)private \(raw: isolation)\(raw: kind) \(raw: signature) -> \(raw: returned) {
            \(raw: body(on: spy, isForwarded: true).indented)
            }
            """
    }

    /// The function under the forwarder's name, whose body asks `spy` first and calls `fake`. It
    /// keeps the function's `@available` and global actor, which the fake's function has too.
    private func copiedForwarder(spy: String, fake: FakeReach) -> DeclSyntax {
        // `var` because its name, attributes and modifiers are set below.
        var function = declaration
        // Without a comment or a line break after it, and with the space it needs before `func`.
        let isolation = declaration.modifiers.filter { modifier in modifier.name.text == "nonisolated" }
            .map { modifier in modifier.trimmed.with(\.trailingTrivia, .space) }
        // The ones to keep go before the function, as text.
        function.attributes = []
        // A `class func` too: nothing overrides the forwarder.
        let keywords: [Keyword] = isStatic ? [.private, .static] : [.private]
        let written = keywords.map { keyword in DeclModifierSyntax(name: .keyword(keyword), trailingTrivia: .space) }
        function.modifiers = DeclModifierListSyntax(written + isolation)
        function.funcKeyword = .keyword(.func, trailingTrivia: .space)
        function.name = .identifier(forwarderName)
        let note = (rethrowsNote + forwardedRethrowsNote).map(GeneratedComment.inBody).joined()
        let forwarder = function.running(note + body(on: spy, fake: fake))
        return "\(raw: declaration.attributes.forCallingAFake)\(forwarder)"
    }

    /// The requirement with a body that calls `spy`, for the spy class written next to a protocol,
    /// and passes an unscripted call on to `fake` when there may be one.
    func implementation(spy: String, access: String, fake: FakeReach?) -> DeclSyntax {
        // `var` because its trivia and access are set below.
        var function = declaration
        // A `rethrows` requirement's note goes inside the body, before its first statement: the
        // spy class is written from each member's trimmed text, which drops a doc comment.
        let parts = fake == nil ? rethrowsNote : rethrowsNote + forwardedRethrowsNote
        let note = parts.map(GeneratedComment.inBody).joined()
        let statements = fake.map { holder in body(on: spy, fake: holder) } ?? body(on: spy)
        function.leadingTrivia = []
        function = function.with(access: access, before: \.funcKeyword)
        return DeclSyntax(function.running(note + statements))
    }
}

extension WithModifiersSyntax {
    /// The requirement with the access level its copy in the spy is written with, unless that is
    /// empty. What is before `keyword`, such as the line break after an attribute on its own line,
    /// goes before the access level, so the attribute never runs into it.
    func with(access: String, before keyword: WritableKeyPath<Self, TokenSyntax>) -> Self {
        guard !access.isEmpty else {
            return self
        }
        let word = self[keyPath: keyword]
        let name = TokenSyntax.identifier(access, leadingTrivia: word.leadingTrivia, trailingTrivia: .space)
        let noTrivia: Trivia = []
        return with(\.modifiers, modifiers + [DeclModifierSyntax(name: name)])
            .with(keyword, word.with(\.leadingTrivia, noTrivia))
    }
}

extension FunctionDeclSyntax {
    /// The function, declared with no body, with one that runs `statements`, laid out as a block.
    fileprivate func running(_ statements: String) -> Self {
        let noTrivia: Trivia = []
        let block = CodeBlockSyntax(
            leftBrace: .leftBraceToken(leadingTrivia: .space, trailingTrivia: .newline),
            statements: "\(raw: statements.indented)",
            rightBrace: .rightBraceToken(leadingTrivia: .newline)
        )
        return with(\.trailingTrivia, noTrivia).with(\.body, block)
    }
}

extension PropertyRequirement {
    /// The private property a `@SpiedProperty` property's accessors go through on a class, with a
    /// fake or without: the accessors pass an unscripted get or set on.
    func forwarder(spy: String, fake _: FakeReach?) -> DeclSyntax {
        "private \(raw: isStatic ? "static " : "")var \(raw: forwarderName): \(raw: spyType) { self.\(raw: spy) }"
    }

    /// The property with accessors that go through `spy`, for the spy class written next to a
    /// protocol, and pass an unscripted get or set on to `fake` when there may be one.
    func implementation(spy: String, access: String, fake: FakeReach?) -> DeclSyntax {
        let prefix = access.isEmpty ? "" : access + " "
        let accessors =
            fake.map { holder in self.accessors(spy: spy, fake: holder) }
            ?? SpiedPropertyMacro.accessors(spy: "self." + spy).map(\.description).joined(separator: "\n")
        return """
            \(raw: prefix)\(raw: isStatic ? "static " : "")var \(raw: baseName): \(raw: type) {
            \(raw: accessors.indented)
            }
            """
    }
}

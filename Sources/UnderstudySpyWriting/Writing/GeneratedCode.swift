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
    /// labels, keeps its isolation and its effects, and calls `spy`.
    func forwarder(spy: String) -> DeclSyntax {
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
        let note = rethrowsNote.map { line in "/// \(line)\n" }.joined()
        return """
            \(raw: note)\(raw: actors)private \(raw: isolation)\(raw: kind) \(raw: signature) -> \(raw: returned) {
            \(raw: body(on: spy, isForwarded: true))
            }
            """
    }

    /// The requirement with a body that calls `spy`, for the spy class written next to a protocol,
    /// and passes an unscripted call on to `fake` when there may be one.
    func implementation(spy: String, access: String, fake: String?) -> DeclSyntax {
        // `var` because its body, trivia and access are set below.
        var function = declaration
        // A `rethrows` requirement's note goes inside the body, before its first statement: the
        // spy class is written from each member's trimmed text, which drops a doc comment.
        let lines = fake == nil ? rethrowsNote : rethrowsNote + forwardedRethrowsNote
        let note = lines.map { line in "// \(line)\n" }.joined()
        let statements = fake.map { holder in body(on: spy, fake: holder) } ?? body(on: spy)
        function.body = CodeBlockSyntax(statements: "\(raw: note + statements)")
        function.leadingTrivia = []
        if !access.isEmpty {
            function.modifiers.append(DeclModifierSyntax(name: .identifier(access), trailingTrivia: .space))
        }
        return DeclSyntax(function)
    }
}

extension PropertyRequirement {
    /// The private property a `@SpiedProperty` property's accessors go through on a class.
    func forwarder(spy: String) -> DeclSyntax {
        "private \(raw: isStatic ? "static " : "")var \(raw: forwarderName): \(raw: spyType) { self.\(raw: spy) }"
    }

    /// The property with accessors that go through `spy`, for the spy class written next to a
    /// protocol, and pass an unscripted get or set on to `fake` when there may be one.
    func implementation(spy: String, access: String, fake: String?) -> DeclSyntax {
        let prefix = access.isEmpty ? "" : access + " "
        let accessors =
            fake.map { holder in self.accessors(spy: spy, fake: holder) }
            ?? SpiedPropertyMacro.accessors(spy: "self." + spy).map(\.description).joined(separator: "\n")
        return """
            \(raw: prefix)\(raw: isStatic ? "static " : "")var \(raw: baseName): \(raw: type) {
            \(raw: accessors)
            }
            """
    }
}

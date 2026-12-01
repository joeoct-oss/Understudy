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
        // Only the generic parameter it returns stays generic: the others reach the spy as their
        // `any` type, which the forwarder takes.
        let generics =
            declaration.genericParameterClause?.parameters
            .first { parameter in parameter.name.text == returnedParameter }
            .map { parameter in "<" + parameter.with(\.trailingComma, nil).trimmedDescription + ">" } ?? ""
        let returned = declaration.signature.returnClause?.type.trimmedDescription ?? GeneratedName.void
        let signature = "\(forwarderName)\(generics)(\(forwarderParameters))\(effects)"
        let kind = isStatic ? "static func" : "func"
        return """
            \(raw: actors)private \(raw: isolation)\(raw: kind) \(raw: signature) -> \(raw: returned) {
            \(raw: body(on: spy))
            }
            """
    }

    /// The requirement with a body that calls `spy`, for the spy class written next to a protocol.
    func implementation(spy: String, access: String) -> DeclSyntax {
        // `var` because its body, trivia and access are set below.
        var function = declaration
        function.body = CodeBlockSyntax(statements: SpiedMacro.body(of: self, spy: spy))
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
    /// protocol.
    func implementation(spy: String, access: String) -> DeclSyntax {
        let prefix = access.isEmpty ? "" : access + " "
        let accessors = SpiedPropertyMacro.accessors(spy: "self." + spy).map(\.description).joined(separator: "\n")
        return """
            \(raw: prefix)\(raw: isStatic ? "static " : "")var \(raw: baseName): \(raw: type) {
            \(raw: accessors)
            }
            """
    }
}

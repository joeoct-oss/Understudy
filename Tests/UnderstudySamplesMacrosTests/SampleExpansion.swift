//
//  SampleExpansion.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import UnderstudySamplesMacros

/// Expands `@Sample` and its marks in a source the way the compiler does, for the tests of what
/// the macros accept and refuse.
enum SampleExpansion {
    /// The identifier of every error Understudy reports, so tools can tell its errors apart.
    private static let understudyError = MessageID(domain: "Understudy", id: "error")

    private static let macros: [String: MacroSpec] = [
        "Sample": MacroSpec(type: SampleMacro.self),
        "SampleDefault": MacroSpec(type: SampleDefaultMacro.self),
        "SampleCase": MacroSpec(type: SampleCaseMacro.self),
        "SampleInit": MacroSpec(type: SampleInitMacro.self),
    ]

    /// The function the macro wrote with this name in an expanded file, if it wrote one.
    static func writtenFunction(named name: String, in file: Syntax) -> FunctionDeclSyntax? {
        file.tokens(viewMode: .sourceAccurate)
            .first { token in
                token.tokenKind == .identifier(name) && token.parent?.is(FunctionDeclSyntax.self) == true
            }?
            .parent?.as(FunctionDeclSyntax.self)
    }

    /// The `#if` clause a written function sits in, such as the `#if DEBUG` the macro wraps its
    /// functions in, or `nil` when it sits in none.
    static func enclosingCondition(of function: FunctionDeclSyntax) -> IfConfigClauseSyntax? {
        sequence(first: Syntax(function), next: \.parent)
            .lazy
            .compactMap { element in element.as(IfConfigClauseSyntax.self) }
            .first
    }

    /// The access level a function is written with, or `nil` for the default.
    static func accessLevel(of function: FunctionDeclSyntax) -> String? {
        let levels = ["public", "package", "internal", "fileprivate", "private"]
        return function.modifiers.first { modifier in levels.contains(modifier.name.text) }?.name.text
    }

    /// Expands the macros in `source`, and gives the expanded file and each diagnostic as
    /// "line:column: source: message", where the source is "understudy.error" for an error with
    /// Understudy's identifier.
    static func expand(_ source: String) -> (Syntax, [String]) {
        let file = Parser.parse(source: source)
        let context = BasicMacroExpansionContext(
            sourceFiles: [file: .init(moduleName: "TestModule", fullFilePath: "test.swift")]
        )
        let expanded = file.expand(
            macroSpecs: macros,
            contextGenerator: { syntax in
                BasicMacroExpansionContext(sharingWith: context, lexicalContext: syntax.allMacroLexicalContexts())
            },
            indentationWidth: .spaces(4)
        )
        let diagnostics = context.diagnostics.map { diagnostic in
            let location = context.location(
                for: diagnostic.position,
                anchoredAt: diagnostic.node,
                fileName: "test.swift"
            )
            let isError = diagnostic.diagnosticID == understudyError && diagnostic.diagMessage.severity == .error
            let source = isError ? "understudy.error" : "other"
            return "\(location.line):\(location.column): \(source): \(diagnostic.message)"
        }
        return (expanded, diagnostics)
    }
}

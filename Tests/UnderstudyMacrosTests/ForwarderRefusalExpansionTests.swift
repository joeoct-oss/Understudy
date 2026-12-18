//
//  ForwarderRefusalExpansionTests.swift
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
import Testing
import UnderstudyMacros

/// What `@Spied` writes for a class's function that `@GenerateSpies` refuses only for its
/// forwarder, after the requirement itself reads fine. The refusal is among
/// `ExpansionTests.refused`.
@Suite("Macros write no forwarder call for a function refused for its forwarder")
struct ForwarderRefusalExpansionTests {
    @Test("A @Spied function refused for its forwarder calls no forwarder, so the refusal is the only error")
    func functionRefusedForItsForwarderCallsNoForwarder() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            final class SpyStore: Store {
                @Spied func collect<Value, Items: Sequence<Value> & Hashable>(_ value: Value) -> Set<Items>
            }
            """
        )

        #expect(diagnostics.count == 1)
        #expect(expanded.description.contains("@GenerateSpies can't write this requirement"))
        #expect(!expanded.description.contains("self.__understudy_collect"))
    }

    // Expands the macros in `source`, and gives the expanded file and the messages of its
    // diagnostics.
    private func expand(_ source: String) -> (Syntax, [String]) {
        let file = Parser.parse(source: source)
        let known = BasicMacroExpansionContext.KnownSourceFile(moduleName: "TestModule", fullFilePath: "test.swift")
        let sourceFiles = [file: known]
        let context = BasicMacroExpansionContext(sourceFiles: sourceFiles)
        let macroSpecs = [
            "GenerateSpies": MacroSpec(type: GenerateSpiesMacro.self),
            "Spied": MacroSpec(type: SpiedMacro.self),
        ]
        let expanded = file.expand(
            macroSpecs: macroSpecs,
            contextGenerator: { syntax in
                BasicMacroExpansionContext(sharingWith: context, lexicalContext: syntax.allMacroLexicalContexts())
            },
            indentationWidth: .spaces(4)
        )
        return (expanded, context.diagnostics.map(\.message))
    }
}

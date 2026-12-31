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
@Suite("Macros stop a @Spied function refused for its forwarder")
struct ForwarderRefusalExpansionTests {
    // Expands the macros in `source`, and gives the expanded file and the messages of its
    // diagnostics.
    static func expand(_ source: String) -> (Syntax, [String]) {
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

    @Test("A @Spied function refused for its forwarder gets the stop body and one diagnostic, with no other error")
    func functionRefusedForItsForwarderGetsTheStopBody() {
        let (expanded, diagnostics) = Self.expand(
            """
            @GenerateSpies
            final class SpyStore: Store {
                @Spied func collect<Value, Items: Sequence<Value> & Hashable>(_ value: Value) -> Set<Items>
            }
            """
        )

        #expect(diagnostics.count == 1)
        #expect(expanded.description.contains("@GenerateSpies can't write this requirement"))
    }
}

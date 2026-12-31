//
//  RethrowsExpansionTests.swift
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

/// What a running test can't show of the code the macros write for a `rethrows` function: the
/// note that its spy never calls the closures it is given. How the spies behave is in
/// `GenericTypedThrowsTests` and `RethrowsSpyTests`; the shapes accepted are in
/// `ExpansionTests.throwingAccepted`.
@Suite("Macros write the spy of a rethrows function")
struct RethrowsExpansionTests {
    /// A `rethrows` requirement's spy never calls the closures it is given, which a running test
    /// can see only as nothing happening, so the code the macro writes says so where a person
    /// reading the expansion looks: a comment in the protocol spy's body, and a doc comment on a
    /// class's forwarder.
    @Test("A rethrows requirement's generated code says it never calls the closure")
    func rethrowsCodeSaysItNeverCallsTheClosure() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Batch {
                func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
            }

            @GenerateSpies
            final class SpyBatch: Batch {
                @Spied func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
            }
            """
        )

        let code = expanded.description
        #expect(diagnostics.isEmpty)
        #expect(code.contains("    // but never calls `body`, so it never throws."))
        #expect(code.contains("/// but never calls `body`, so it never throws."))
    }

    @Test("A rethrows requirement's generated code says a working fake gets the closure, where the spy can have one")
    func rethrowsCodeSaysAFakeGetsTheClosure() {
        let mentions = ["", "init()"].map { member in
            let (expanded, diagnostics) = expand(
                """
                @GenerateSpies
                protocol Batch {
                    \(member)
                    func run(_ body: () throws -> Void) rethrows
                }
                """
            )
            #expect(diagnostics.isEmpty)
            return expanded.description.ranges(of: "// A working fake behind it gets the closure").count
        }

        // In the spy and in the forwarding extension; a protocol with an init has neither a fake
        // nor an extension.
        let expected = [2, 0]
        #expect(mentions == expected)
    }

    @Test("A rethrows requirement's generated code names the autoclosure whose error it passes on")
    func rethrowsCodeNamesTheAutoclosureItEvaluates() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Batch {
                func run(_ body: () throws -> Void, _ value: @autoclosure () throws -> Int) rethrows
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(
            expanded.description
                .contains("    // but never calls `body`, so it throws only what `value` throws.")
        )
    }

    @Test("A rethrows function's forwarder keeps nonisolated apart from func, whatever stands between them")
    func nonisolatedStaysApartFromFunc() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies(forwardingTo: (any Batch).self)
            final class SpyBatch: Batch {
                @Spied nonisolated
                // Reads the disk.
                func each(_ work: () throws -> Void) rethrows
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("private nonisolated func __understudy_4each1_("))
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

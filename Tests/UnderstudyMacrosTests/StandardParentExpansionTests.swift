//
//  StandardParentExpansionTests.swift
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

/// What a running test can't show of the spy the macro declares next to a protocol that inherits
/// `Identifiable`: that the spy lists no parent spy for it, and which members it writes
/// `nonisolated`. How the spies behave is in `StandardParentTests`; the refusals are among
/// `ExpansionTests.refused`.
@Suite("Macros write the spy of a protocol with standard library parents")
struct StandardParentExpansionTests {
    @Test("An Identifiable parent needs no spy: the spy adopts the protocol alone and writes no id")
    func identifiableParentNeedsNoSpy() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Ledger: Identifiable, Sendable {
                func entries() -> [Int]
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class LedgerSpy: Ledger {"))
        #expect(!expanded.description.contains("identifiableSpy"))
        #expect(!expanded.description.contains(" id"))
        #expect(expanded.description.contains("protocol LedgerSpyForwarding: Ledger, AnyObject {"))
    }

    @Test("A class spy keeps a declared id isolated as written, like any property")
    func classSpyKeepsTheIDAsWritten() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Account: Identifiable {
                var id: UUID { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("    let idSpy: Understudy.PropertySpy<UUID>\n"))
        #expect(expanded.description.contains("    var id: UUID {"))
        #expect(!expanded.description.contains("nonisolated"))
    }

    @Test("Under a global actor the declared id and its spy are nonisolated, and the rest is not")
    func globalActorSpyReadsTheIDNonisolated() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            @MainActor
            public protocol AccountRow: Identifiable {
                var id: UUID { get }
                var title: String { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("public nonisolated let idSpy: Understudy.PropertySpy<UUID>\n"))
        #expect(expanded.description.contains("public nonisolated var id: UUID {"))
        #expect(expanded.description.contains("public let titleSpy: Understudy.PropertySpy<String>\n"))
        #expect(expanded.description.contains("public var title: String {"))
    }

    @Test("On an actor the declared id is nonisolated, as every spy of an actor already is")
    func actorSpyReadsTheIDNonisolated() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Vault: Actor, Identifiable {
                var id: UUID { get set }
                static var name: String { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("actor VaultSpy: Vault, Understudy.StaticSpies {"))
        #expect(expanded.description.contains("nonisolated let idSpy: Understudy.PropertySpy<UUID>\n"))
        #expect(expanded.description.contains("nonisolated var id: UUID {"))
        #expect(!expanded.description.contains("nonisolated var name"))
    }

    // Expands the macros in `source`, and gives the expanded file and the messages of its
    // diagnostics.
    private func expand(_ source: String) -> (Syntax, [String]) {
        let file = Parser.parse(source: source)
        let known = BasicMacroExpansionContext.KnownSourceFile(moduleName: "TestModule", fullFilePath: "test.swift")
        let sourceFiles = [file: known]
        let context = BasicMacroExpansionContext(sourceFiles: sourceFiles)
        let macroSpecs = ["GenerateSpies": MacroSpec(type: GenerateSpiesMacro.self)]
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

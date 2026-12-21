//
//  ProtocolNameExpansionTests.swift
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

/// The names the macro writes from a protocol's name and its parents' names, for the shapes in
/// `ExpansionTests.protocolNameAccepted`. Where the spies go is checked here, since a test can't
/// build a protocol it isn't available for; `KeywordNameSpyTests` builds and calls the escaped
/// and keyword-labelled ones.
@Suite("Macros name a protocol's spy and its parents' spies as Swift can read them")
struct ProtocolNameExpansionTests {
    @Test("A protocol named in backticks gets its spy and forwarding protocol named without them")
    func escapedProtocolGetsBareSpyNames() throws {
        let source = try #require(ExpansionTests.protocolNameAccepted.first).source

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("final class DockSpy: `Dock`"))
        #expect(code.contains("protocol DockSpyForwarding: `Dock`"))
        #expect(code.contains("final class PierSpy: `Pier`, DockSpyForwarding"))
        #expect(code.contains("init(dock: DockSpy)"))
        #expect(!code.contains("`Spy"))
    }

    @Test("A parent whose spy's label is a keyword is read in backticks in the initializer's body")
    func keywordLabelIsEscapedWhereItIsAValue() throws {
        let source = try #require(ExpansionTests.protocolNameAccepted.dropFirst().first).source

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("init(class: ClassSpy)"))
        #expect(code.contains("self.classSpy = `class`"))
    }

    @Test(
        "A deprecated, renamed, obsoleted or unavailable protocol puts its @available on every declaration",
        arguments: [
            ("Ledger", "@available(*, deprecated, message: \"Keep notes in a journal\")"),
            ("Quill", "@available(*, deprecated, renamed: \"Pen\")"),
            ("Sextant", "@available(macOS, obsoleted: 99)"),
            ("Wreck", "@available(*, unavailable)"),
        ]
    )
    func everyKindOfAvailabilityIsOnEveryDeclaration(name: String, availability: String) throws {
        let source = try #require(
            ExpansionTests.protocolNameAccepted.first { accepted in accepted.source.contains("protocol Ledger") }
        ).source

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("\(availability)\nfinal class \(name)Spy"))
        #expect(code.contains("\(availability)\nprotocol \(name)SpyForwarding"))
        #expect(code.contains("\(availability)\nextension \(name) where Self: \(name)SpyForwarding"))
    }

    @Test("A protocol's @available is on its spy, its forwarding protocol and its forwarding extension")
    func availabilityIsOnEveryDeclaration() throws {
        let source = try #require(ExpansionTests.protocolNameAccepted.dropLast().last).source

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("@available(macOS 99, iOS 99, *)\nfinal class BeaconSpy"))
        #expect(code.contains("@available(macOS 99, iOS 99, *)\nprotocol BeaconSpyForwarding"))
        #expect(code.contains("@available(macOS 99, iOS 99, *)\nextension Beacon where Self: BeaconSpyForwarding"))
    }

    @Test("A protocol's @available under an #if keeps its #if, with only the @available inside")
    func conditionalAvailabilityKeepsItsCondition() throws {
        let source = try #require(ExpansionTests.protocolNameAccepted.last).source
        let condition = """
            #if os(macOS)
            @available(macOS 99, *)
            #elseif os(iOS)
            #else
            @available(*, deprecated)
            #endif

            """

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains(condition + "final class LanternSpy"))
        #expect(code.contains(condition + "protocol LanternSpyForwarding"))
        #expect(code.contains(condition + "extension Lantern where Self: LanternSpyForwarding"))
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

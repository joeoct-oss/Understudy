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
    @Test("A child of a protocol named in backticks takes its parent's spy under a label without them")
    func escapedParentGetsABareLabel() throws {
        let source = try fixture("a protocol named in backticks, and its child")

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("init(dock: DockSpy)"))
    }

    @Test("A child of a parent named with its module, in backticks, labels its spy with both names bare")
    func moduleQualifiedEscapedParentGetsABareJoinedLabel() throws {
        let source = try fixture("a child of a parent named with its module, in backticks")

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("final class QuaySpy: Quay, Harbour.DockSpyForwarding {"))
        #expect(code.contains("let harbourDockSpy: Harbour.DockSpy"))
        #expect(code.contains("init(harbourDock: Harbour.DockSpy)"))
        #expect(!code.contains("`Dock`Spy"))
    }

    @Test("A parent whose name is a keyword gives the child's initializer that keyword as its label")
    func keywordParentGivesAKeywordLabel() throws {
        let source = try fixture("a parent whose spy's label is a keyword")

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("init(class: ClassSpy)"))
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
        let source = try fixture("protocols deprecated, renamed, obsoleted and unavailable")

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("\(availability)\nfinal class \(name)Spy"))
        #expect(code.contains("\(availability)\nprotocol \(name)SpyForwarding"))
        #expect(code.contains("\(availability)\nextension \(name) where Self: \(name)SpyForwarding"))
    }

    @Test(
        "A protocol a child can't forward to puts its @available on the protocol standing in for forwarding",
        arguments: ["Kiln", "Forge"]
    )
    func availabilityIsOnTheUnavailableForwardingProtocol(name: String) throws {
        let source = try fixture("protocols with @available that a child can't forward to, one named in backticks")

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("@available(macOS 99, *)\nfinal class \(name)Spy"))
        let message =
            "@GenerateSpies: '\(name)' declares an init, so the spy of a protocol that inherits it can't "
            + "forward to its spy; use @GenerateSpies on a class or an actor that conforms to that protocol"
        let standIn =
            "@available(macOS 99, *)\n@available(*, unavailable, message: \"\(message)\")\n"
            + "protocol \(name)SpyForwarding {"
        #expect(code.contains(standIn))
        #expect(!code.contains("where Self: \(name)SpyForwarding"))
    }

    @Test("A protocol's @available is on its spy, its forwarding protocol and its forwarding extension")
    func availabilityIsOnEveryDeclaration() throws {
        let source = try fixture("a protocol with @available")

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("@available(macOS 99, iOS 99, *)\nfinal class BeaconSpy"))
        #expect(code.contains("@available(macOS 99, iOS 99, *)\nprotocol BeaconSpyForwarding"))
        #expect(code.contains("@available(macOS 99, iOS 99, *)\nextension Beacon where Self: BeaconSpyForwarding"))
    }

    @Test("A protocol's @available under an #if keeps its #if, with only the @available inside")
    func conditionalAvailabilityKeepsItsCondition() throws {
        let source = try fixture("a protocol with @available under #if")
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

    @Test("A protocol's @available under nested #if keeps both, and an #if with no @available is left out")
    func nestedConditionalAvailabilityKeepsEveryCondition() throws {
        let source = try fixture("a protocol with @available under nested #if, and an #if with no @available")
        let condition = """
            #if os(macOS)
            #if compiler(>=6.0)
            @available(macOS 99, *)
            #else
            #endif
            #endif

            """

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains(condition + "final class TorchSpy"))
        #expect(code.contains(condition + "protocol TorchSpyForwarding"))
        #expect(code.contains(condition + "extension Torch where Self: TorchSpyForwarding"))
        // What the macro writes starts at the spy's doc comment, after the protocol it expands.
        let written = try #require(code.split(separator: "/// A spy for `Torch`").last)
        #expect(!written.contains("DEBUG"))
        #expect(!written.contains("@preconcurrency"))
    }

    @Test("A protocol a child can't forward to keeps the #if of its @available on its stand-in")
    func conditionalAvailabilityIsOnTheUnavailableForwardingProtocol() throws {
        let source = try fixture("a protocol a child can't forward to, with @available under #if")
        let condition = """
            #if os(macOS)
            @available(macOS 99, *)
            #endif

            """
        let message =
            "@GenerateSpies: 'Kettle' declares an init, so the spy of a protocol that inherits it can't "
            + "forward to its spy; use @GenerateSpies on a class or an actor that conforms to that protocol"

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains(condition + "final class KettleSpy"))
        let standIn =
            condition + "@available(*, unavailable, message: \"\(message)\")\nprotocol KettleSpyForwarding {"
        #expect(code.contains(standIn))
        #expect(!code.contains("where Self: KettleSpyForwarding"))
    }

    @Test("A protocol's @available comes before its global actor on the spy and its forwarding declarations")
    func availabilityComesBeforeTheGlobalActor() throws {
        let source = try fixture("a protocol with @available and a global actor")
        let declarations = [
            "final class SignalSpy",
            "protocol SignalSpyForwarding",
            "extension Signal where Self: SignalSpyForwarding",
        ]

        let (expanded, diagnostics) = expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        for declaration in declarations {
            let header = try #require(attributes(before: declaration, in: code))
            let availability = try #require(header.firstRange(of: "@available(macOS 99, *)"))
            let actor = try #require(header.firstRange(of: "@MainActor"))
            #expect(availability.upperBound <= actor.lowerBound, "\(declaration)")
        }
    }

    /// The text written right before `declaration` in `code`, from the blank line before it: its
    /// doc comment and attributes.
    private func attributes(before declaration: String, in code: String) -> Substring? {
        let blocks = code.split(separator: "\n\n")
        guard let block = blocks.first(where: { block in block.contains(declaration) }),
            let start = block.firstRange(of: declaration)?.lowerBound
        else {
            return nil
        }
        return block[..<start]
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

    /// The source of the fixture in `ExpansionTests.protocolNameAccepted` named `name`, so a test
    /// reads the protocols it means whatever order the fixtures are in.
    private func fixture(_ name: String) throws -> String {
        try #require(ExpansionTests.protocolNameAccepted.first { accepted in accepted.name == name }).source
    }
}

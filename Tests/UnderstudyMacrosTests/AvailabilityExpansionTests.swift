//
//  AvailabilityExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// Where the macro puts a protocol's `@available` attributes, for the shapes in
/// `ExpansionTests.protocolNameAccepted`. Where they go is checked here, since a test can't build
/// a protocol it isn't available for; `AvailabilitySpyTests` builds and calls each shape.
@Suite("Macros copy a protocol's @available onto its spy and its forwarding declarations")
struct AvailabilityExpansionTests {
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

    /// Expands the macros in `source`, as `ProtocolNameExpansionTests` does.
    private func expand(_ source: String) -> (Syntax, [String]) {
        ProtocolNameExpansionTests.expand(source)
    }

    /// The source of the fixture in `ExpansionTests.protocolNameAccepted` named `name`.
    private func fixture(_ name: String) throws -> String {
        try ProtocolNameExpansionTests.fixture(name)
    }
}

//
//  WrittenBodyExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import SwiftSyntax
import Testing

/// Details of a double's members that build and behave the same when they are wrong, or go wrong
/// only for a protocol no other test has, so only the text the macro writes shows them.
@Suite("A double's members are written as their requirement needs, and no wider")
struct WrittenBodyExpansionTests {
    /// What a closure a generic function takes can be called with, and whether a spy can call it.
    static let closureArguments = [
        ("@Sendable (Int) -> Void, Value", true),
        ("@escaping (Int) -> Void, Value", true),
        ("inout Int, Value", false),
        ("@autoclosure () -> Int, Value", false),
    ]

    /// A requirement of a protocol on the main actor, and the first line of the extension that
    /// forwards a child's calls to its spy; none where a child's spy can't forward them.
    static let mainActorRequirements: [(requirement: String, openings: [String])] = [
        ("var title: String { get }", ["extension Screen where Self: ScreenSpyForwarding {"]),
        ("nonisolated var title: String { get }", ["extension Screen where Self: ScreenSpyForwarding {"]),
        ("subscript(row: Int) -> String { get }", ["extension Screen where Self: ScreenSpyForwarding {"]),
        ("subscript(row: Int) -> String { get async }", ["extension Screen where Self: ScreenSpyForwarding {"]),
        (
            "nonisolated subscript(row: Int) -> String { get async }",
            ["extension Screen where Self: ScreenSpyForwarding, Self: Swift.Sendable {"]
        ),
        ("nonisolated subscript(row: Int) -> String { get }", []),
    ]

    /// How a protocol is isolated, and its spies that never pass a call on to a working fake.
    static let isolations: [(opening: String, kept: String?)] = [
        ("protocol Screen", nil),
        (
            "@MainActor protocol Screen",
            "`badgeSpy`, `titleSpy`, `subscriptBadgeSpy`, `subscriptCellSpy`, `subscriptOtherSpy`"
        ),
        ("protocol Screen: Actor", "`kindSpy`, `subscriptKindSpy`, `subscriptNameSpy`, `subscriptOtherSpy`"),
    ]

    /// An init of a protocol on the main actor, and the ones its spy gets that are off it.
    static let mainActorInits: [(requirement: String, nonisolatedInits: [String])] = [
        ("init(title: String)", []),
        (
            "nonisolated init(title: String)",
            ["nonisolated init() { }", "nonisolated convenience init(title: String) {"]
        ),
        ("nonisolated init()", ["nonisolated init() {"]),
    ]

    /// What an `Equatable` protocol restates, and whether the spy writes it by identity.
    static let restatedEqualities = [
        ("static func == (left: Self, right: Self) -> Bool", true),
        ("static func == (left: Self, right: Int) -> Bool", false),
        ("static func == (left: Self, right: Self) -> Int", false),
        ("static func != (left: Self, right: Self) -> Bool", false),
    ]

    @Test(
        "A child's spy must be Sendable only for an async requirement off the parent's global actor",
        arguments: mainActorRequirements
    )
    func forwardingAsksForSendableOnlyToCross(requirement: String, openings: [String]) {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            @MainActor
            protocol Screen {
                \(requirement)
            }
            """
        )

        #expect(diagnostics.isEmpty)
        let extensions = expanded.description.split(separator: "\n").filter { line in line.hasPrefix("extension ") }
        #expect(extensions.map(String.init) == openings)
    }

    @Test("An unscripted optional answer is unwrapped only when it turns back into the caller's type")
    func optionalAnswerIsUnwrappedForAGenericOne() {
        let requirements = ["func next() -> Int?", "func next<Value>() -> Value?"]
        let written = requirements.map { requirement in
            ProtocolNameExpansionTests.expand("@GenerateSpies\nprotocol Queue {\n    \(requirement)\n}").0.description
        }

        let unwrapsFirst = written.map { text in text.contains("guard let __understudy_answer else {") }
        let expected = [false, true]
        #expect(unwrapsFirst == expected)
    }

    @Test("A double of its own keeps its fakes private, and names the static functions its type never gets")
    func ownFakesArePrivate() {
        let (expanded, diagnostics) = ForwarderRefusalExpansionTests.expand(
            """
            @GenerateSpies(forwardingTo: (any Store).self)
            public final class SpyStore: Store {
                @Spied public func save(_ text: String)
                @Spied public static func load() -> String
                @Spied public static func keep(_ values: Int...)
            }
            """
        )

        #expect(diagnostics.isEmpty)
        let written = expanded.description
        #expect(written.contains("\n    private let __understudy_fake: Understudy.WorkingFake<any Store>\n"))
        #expect(written.contains("\n    private static var __understudy_fakeType: Understudy.WorkingFakeType<"))
        #expect(written.contains("// Never passed on to the type, so scripted as usual: `keepSpy`.\n"))
    }

    @Test("A fake's protocol in parentheses that something follows is refused, not cut short")
    func protocolWithMoreAfterItsParenthesesIsRefused() {
        let (_, diagnostics) = ForwarderRefusalExpansionTests.expand(
            """
            @GenerateSpies(forwardingTo: (any Store)?.self)
            final class SpyStore: Store {
                @Spied func save(_ text: String)
            }
            """
        )

        let expected = [
            "@GenerateSpies: name the protocol the fake conforms to, such as forwardingTo: (any Store).self"
        ]
        #expect(diagnostics == expected)
    }

    @Test("An init that takes the spy's own labels in another order can't be mistaken for its initializer")
    func initWithLabelsInAnotherOrderIsWritten() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf {
                init(size: Int, name: String)
                var name: String { get }
                var size: Int { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("convenience init(size: Int, name: String) {"))
    }

    @Test("A static function that takes a type of the module's own named ID still goes to the fake's type")
    func functionWithAnotherTypeNamedIDIsPassedOn() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf {
                static func label(of card: ID) -> String
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("statics.labelSpy.willForward()"))
    }

    @Test("A closure is recorded when a spy can call it with each of its arguments", arguments: closureArguments)
    func closureTakesWhatASpyCanPass(arguments: String, isAccepted: Bool) {
        let (_, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Loader {
                func load<Value>(_ work: @escaping (\(arguments)) -> Void)
            }
            """
        )

        let refusal = ["@GenerateSpies: 'load' uses 'Value' inside another type; write its double by hand"]
        #expect(diagnostics == (isAccepted ? [] : refusal))
    }

    @Test("An inout optional of a generic type is handed to the spy whole")
    func inoutOptionalIsCastWhole() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Loader {
                func swap<Value>(_ item: inout Value?)
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("var __understudy_input: (Any)? = item\n"))
    }

    @Test("Only a function that turns a generic value back can't have a parameter named like the module Swift")
    func parameterNamedSwiftIsRefusedWhereItHidesTheModule() {
        let messages = ["Value", "inout Value"].map { type in
            ProtocolNameExpansionTests.expand(
                """
                @GenerateSpies
                protocol Loader {
                    func load<Value>(_ item: \(type), Swift: Int)
                }
                """
            ).1
        }

        let refusal = "@GenerateSpies: 'load' has a parameter named 'Swift', a module its spy uses; rename it"
        let expected = [[], [refusal]]
        #expect(messages == expected)
    }

    @Test("A metatype is recorded without its constraint, so that one may name another generic parameter")
    func metatypeOfAConstrainedParameterIsRecorded() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Loader {
                func load<Value, Item: Wrapped<Value>>(_ type: Item.Type, for value: Value)
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("let loadSpy = Understudy.Spy<(type: Any.Type, value: Any), Swift.Void>"))
    }

    @Test("A subscript with no index is refused, and its get stops the test")
    func subscriptWithNoIndexStops() {
        let (expanded, diagnostics) = ForwarderRefusalExpansionTests.expand(
            """
            @GenerateSpies
            final class SpyTable: Table {
                subscript() -> Int { @Spied get {} }
            }
            """
        )

        let expected = ["@GenerateSpies: 'subscript' has no index; write its double by hand"]
        #expect(diagnostics == expected)
        #expect(expanded.description.contains("@GenerateSpies can't write this requirement"))
    }

    @Test("A fake gets only what the double's actor can hand over to it", arguments: isolations)
    func fakeGetsWhatTheActorCanHandOver(opening: String, kept: String?) {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            \(opening) {
                var kind: Any.Type { get }
                nonisolated var badge: Any.Type { get }
                nonisolated var title: String { get }
                subscript(row: Int) -> String { get }
                subscript(kind: Any.Type) -> String { get }
                subscript(name: String) -> Any.Type { get }
                nonisolated subscript(badge: Any.Type) -> String { get }
                nonisolated subscript(cell: Int) -> String { get }
                @Other subscript(other: Int) -> String { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        let onOneLine = expanded.description.replacing(#/\n +\/\/ /#, with: " ")
        let note = onOneLine.firstMatch(of: #/Never passed on to the fake, so scripted as usual: (.*)\./#)?.output.1
        #expect(note.map(String.init) == kept)
    }

    @Test("Only a spy with a nonisolated init has an init of its own off the actor", arguments: mainActorInits)
    func initsOffTheActor(requirement: String, nonisolatedInits: [String]) {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            @MainActor
            protocol Screen {
                \(requirement)
                func show()
            }
            """
        )

        #expect(diagnostics.isEmpty)
        // The protocol's own init comes before the spy.
        let spy = expanded.description.components(separatedBy: "final class ScreenSpy").last ?? ""
        let written = spy.split(separator: "\n").map { line in String(line.drop { character in character == " " }) }
        let offTheActor = written.filter { line in line.hasPrefix("nonisolated") && line.contains("init(") }
        #expect(offTheActor == nonisolatedInits)
    }

    @Test("Only the standard library's own == is written by identity", arguments: restatedEqualities)
    func onlyEqualityItselfIsWrittenByIdentity(requirement: String, isAccepted: Bool) {
        let (_, diagnostics) = ProtocolNameExpansionTests.expand(
            "@GenerateSpies\nprotocol Shelf: Equatable {\n    \(requirement)\n}"
        )

        let name = requirement.contains("!=") ? "!=" : "=="
        let refusal = ["@GenerateSpies: '\(name)' is an operator; write its double by hand"]
        #expect(diagnostics == (isAccepted ? [] : refusal))
    }

    @Test("The only inout argument of a plain type is changed in place, in a generic function too")
    func plainInoutArgumentIsChangedInPlace() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            "@GenerateSpies\nprotocol Counter {\n    func bump<Value>(_ count: inout Int) -> Value\n}"
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("self.bumpSpy.scriptedAnswer(toChanging: &count)"))
    }

    @Test("A closure that gives a tuple with a generic value is called once, not once for each part")
    func closureThatGivesATupleIsCalledOnce() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Loader {
                func each<Value>(_ item: @escaping (Value) async throws -> (Value, Int))
            }
            """
        )

        #expect(diagnostics.isEmpty)
        let extensionStart = "extension Loader where"
        let spy = expanded.description.components(separatedBy: extensionStart).first ?? ""
        #expect(spy.ranges(of: "try await item(").count == 1)
    }

    @Test("A comment before a function's keyword stays out of its forwarder")
    func commentBeforeTheKeywordIsNotCopied() {
        let (expanded, diagnostics) = ForwarderRefusalExpansionTests.expand(
            """
            @GenerateSpies(forwardingTo: (any Store).self)
            final class SpyStore: Store {
                @Spied
                // Reads the disk.
                func load() -> Int
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("    private func __understudy_load() -> Int {"))
    }
}

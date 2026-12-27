//
//  WorkingFakeExpansionTests.swift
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

/// Which protocols' spies can stand in front of a working fake, and what `init(forwardingTo:)`
/// takes. Each test checks the lines that matter, never the whole expansion; what the spies do is
/// in `ProtocolSpyForwardingTests`.
@Suite("Macros write the initializer that takes a working fake")
struct WorkingFakeExpansionTests {
    // Each source with the one diagnostic it gives: its line and column, its message, and no
    // fix-it.
    private static let refused: [(String, String)] = [
        (
            "@GenerateSpies(forwardingTo: (any Base).self)\nprotocol Store {\n    func next() -> Int\n}",
            "1:1: understudy.error: @GenerateSpies: "
                + "'forwardingTo' is for a class or an actor; a protocol's spy has "
                + "'init(forwardingTo:)' without it"
        ),
        (
            "@GenerateSpies(forwardingTo: (any Store).self)\nactor SpyStore: Store {\n"
                + "    @SpiedProperty var name: String\n}",
            "1:1: understudy.error: @GenerateSpies: "
                + "none of the spied requirements can go to a working fake; remove 'forwardingTo'"
        ),
        (
            "@GenerateSpies(forwardingTo: (any Store).self)\nfinal class SpyStore: Store {\n"
                + "    @SpiedProperty static var limit: Int\n    @Spied static func sum(_ numbers: Int...)\n}",
            "1:1: understudy.error: @GenerateSpies: "
                + "none of the spied requirements can go to a working fake; remove 'forwardingTo'"
        ),
        (
            "@GenerateSpies(forwardingTo: (any Store).self)\nactor SpyStore: Store {\n"
                + "    nonisolated var unownedExecutor: UnownedSerialExecutor { host.unownedExecutor }\n"
                + "    @Spied func next() -> Int\n}",
            "3:21: understudy.error: @GenerateSpies: "
                + "the double runs on its fake's executor, so @GenerateSpies writes 'unownedExecutor'; "
                + "remove this one"
        ),
        (
            "@GenerateSpies(forwardingTo: MemoryStore.self)\nfinal class SpyStore: Store {\n"
                + "    @Spied func next()\n}",
            "1:30: understudy.error: @GenerateSpies: "
                + "name the protocol the fake conforms to, such as forwardingTo: (any Store).self"
        ),
        (
            "@GenerateSpies(forwardingTo: (any Store).self)\nfinal class SpyStore: Store {\n"
                + "    @Spied func sum(_ numbers: Int...)\n}",
            "1:1: understudy.error: @GenerateSpies: "
                + "none of the spied requirements can go to a working fake; remove 'forwardingTo'"
        ),
    ]

    @Test(
        "The initializer takes the fake and the answers of the requirements the fake can't get",
        arguments: [
            ("func next() -> Int", "init(forwardingTo __understudy_fake: some Store) {"),
            ("var name: String { get set }", "init(forwardingTo __understudy_fake: some Store & Swift.AnyObject) {"),
            (
                "func next() -> Int\n    func total(_ numbers: Int...) -> Tally",
                "init(forwardingTo __understudy_fake: some Store, total: Tally) {"
            ),
            (
                "func next() -> Int\n    var size: Int { get async }",
                "init(forwardingTo __understudy_fake: some Store, size: Int = 0) {"
            ),
            (
                "func next() -> Int\n    var size: Tally { get throws }",
                "init(forwardingTo __understudy_fake: some Store, size: Tally) {"
            ),
            (
                "func next() -> Int\n    func log(_ message: @autoclosure @Sendable () -> String) -> Tally",
                "init(forwardingTo __understudy_fake: some Store, log: Tally) {"
            ),
            (
                "func next() -> Int\n    static var limit: Int { get set }",
                "init(forwardingTo __understudy_fake: some Store) {"
            ),
        ]
    )
    func initializerTakesTheFake(requirements: String, initializer: String) {
        let expanded = expand("@GenerateSpies\npublic protocol Store {\n    \(requirements)\n}")

        #expect(expanded.contains("public " + initializer))
    }

    @Test("The fake's parameter never has the name of a parent's")
    func parentWithTheFakesName() {
        let expanded = expand("@GenerateSpies\nprotocol Store: __understudy_fake {\n    func next() -> Int\n}")
        let parent = "__understudy_fake: __understudy_fakeSpy"

        #expect(expanded.contains("init(forwardingTo __understudy_fake_: some Store, \(parent)) {"))
    }

    @Test("A protocol's primary associated types are in the type of the fake")
    func primaryAssociatedTypes() {
        let expanded = expand(
            "@GenerateSpies\nprotocol Store<Item> {\n    associatedtype Item\n    func item() -> Item?\n}"
        )

        #expect(expanded.contains("init(forwardingTo __understudy_fake: some Store<Item>) {"))
    }

    @Test(
        "A protocol whose spy can't have a fake, or whose requirements can't reach it, gets no such initializer",
        arguments: [
            "@GenerateSpies\nprotocol Store: Actor {\n    func next() -> Int\n    var unownedExecutor: Int { get }\n}",
            "@GenerateSpies\nprotocol Store {\n    init(name: String)\n    func next() -> Int\n}",
            "@GenerateSpies\nprotocol Store {\n    associatedtype Item\n    func item() -> Item?\n}",
            "@GenerateSpies\nprotocol Store: Identifiable {\n    func find(_ other: ID) -> Bool\n}",
            "@GenerateSpies\nprotocol Store {\n    static func reset()\n    func sum(_ numbers: Int...)\n}",
            "@GenerateSpies\nprotocol Store {\n    @available(macOS 14, *) var size: Int { get }\n}",
            "@MainActor\n@GenerateSpies\nprotocol Store {\n    nonisolated func next() -> Int\n}",
            "@MainActor\n@GenerateSpies\nprotocol Store: Identifiable {\n    var id: Int { get }\n}",
        ]
    )
    func protocolsWithNoFake(source: String) {
        let expanded = expand(source)

        #expect(expanded.contains("StoreSpy"))
        #expect(!expanded.contains("init(forwardingTo"))
    }

    @Test(
        "An actor protocol's spy takes an actor, and runs on its executor when a call can't await it",
        arguments: [
            ("func next() -> Int", true),
            ("var name: String { get set }", true),
            ("subscript(index: Int) -> Int { get }", true),
            ("func next() async -> Int", false),
            ("nonisolated func next() -> Int", false),
            ("subscript(index: Int) -> Int { get async }", false),
        ]
    )
    func actorProtocolTakesTheFake(requirement: String, sharesExecutor: Bool) {
        let expanded = expand("@GenerateSpies\npublic protocol Store: Actor {\n    \(requirement)\n}")

        #expect(expanded.contains("public init(forwardingTo __understudy_fake: some Store) {"))
        #expect(expanded.contains("public nonisolated var unownedExecutor:") == sharesExecutor)
    }

    @Test(
        "The initializer takes the answers of the requirements an actor can't get",
        arguments: [
            ("func each(_ body: () throws -> Void) rethrows -> Tally", "each: Tally"),
            ("func fix(_ name: inout String) -> Tally", "fix: Tally"),
            ("func load<Kind: Decodable>(_ kind: Kind.Type) -> Tally", "load: Tally"),
            ("func load<Kind: Decodable>(_ kind: Kind.Type) async -> Tally", "load: Tally"),
            ("func open(_ kind: any Decodable.Type) -> Tally", "open: Tally"),
            ("@MainActor func draw() -> Tally", "draw: Tally"),
            ("@Depot func draw() -> Tally", "draw: Tally"),
        ]
    )
    func actorProtocolKeeps(requirement: String, answer: String) {
        let expanded = expand(
            "@GenerateSpies\nprotocol Store: Actor {\n    func next() -> Int\n    \(requirement)\n}"
        )

        #expect(expanded.contains("init(forwardingTo __understudy_fake: some Store, \(answer)) {"))
    }

    @Test(
        "A metatype that is visibly Sendable goes to the actor",
        arguments: [
            "func load<Kind: Decodable & Sendable>(_ kind: Kind.Type) -> Tally",
            "func load<Kind: Error>(_ kind: Kind.Type) -> Tally",
            "func load(_ kind: (any Decodable & Sendable).Type) -> Tally",
            "func load(_ kind: any Sendable.Type) -> Tally",
        ]
    )
    func sendableMetatypeReachesTheActor(requirement: String) {
        let expanded = expand("@GenerateSpies\nprotocol Store: Actor {\n    \(requirement)\n}")

        #expect(expanded.contains("init(forwardingTo __understudy_fake: some Store) {"))
    }

    @Test(
        "forwardStatics takes a type any actor can call, unless the protocol may be on a global actor",
        arguments: [
            ("@GenerateSpies", "public static func", "(some Store & Understudy.FakeOnAnyActor).Type"),
            ("@MainActor\n@GenerateSpies", "public nonisolated static func", "(some Store).Type"),
            ("@Depot\n@GenerateSpies", "public static func", "(some Store).Type"),
        ]
    )
    func staticsTakeTheType(attributes: String, start: String, type: String) {
        let expanded = expand("\(attributes)\npublic protocol Store {\n    static func reset()\n}")

        #expect(expanded.contains("\(start) forwardStatics(to type: \(type)) {"))
        // With no instance member to pass on, the spy takes no fake.
        #expect(!expanded.contains("init(forwardingTo"))
    }

    @Test("forwardStatics names the static requirements the type never gets")
    func keptStaticsAreNamed() {
        let expanded = expand(
            "@GenerateSpies\nprotocol Store {\n    init(name: String)\n    static func reset()\n"
                + "    static func sum(_ numbers: Int...)\n}"
        )

        #expect(expanded.contains("// Never passed on to the type, so scripted as usual: `initSpy`, `sumSpy`."))
    }

    @Test(
        "A spy with no static requirement the type can get has no forwardStatics",
        arguments: [
            "@GenerateSpies\nprotocol Store {\n    func next() -> Int\n}",
            "@GenerateSpies\nprotocol Store {\n    init(name: String)\n    static func sum(_ numbers: Int...)\n}",
            "@MainActor\n@GenerateSpies\nprotocol Store {\n    nonisolated static func reset()\n}",
            "@GenerateSpies\nfinal class SpyStore: Store {\n    @Spied static func reset()\n}",
        ]
    )
    func noStaticsToForward(source: String) {
        let expanded = expand(source)

        #expect(expanded.contains("Spy"))
        #expect(!expanded.contains("forwardStatics"))
    }

    @Test(
        "A double of its own takes a type for its static functions, and no fake when it has only those",
        arguments: [
            ("(any Store).self", "public final class", "(some Store & Understudy.FakeOnAnyActor).Type"),
            ("(any Store<Item>).self", "public actor", "(some Store<Item> & Understudy.FakeOnAnyActor).Type"),
            ("(any Store & Depot).self", "public class", "(some Store & Depot & Understudy.FakeOnAnyActor).Type"),
            ("(any Store).self", "@MainActor public final class", "(some Store).Type"),
        ]
    )
    func doubleStaticsTakeTheType(argument: String, kind: String, type: String) {
        let expanded = expand(
            "@GenerateSpies(forwardingTo: \(argument))\n\(kind) SpyStore: Store {\n"
                + "    @Spied public static func reset()\n"
                + "    @SpiedProperty public static var limit: Int\n}"
        )

        #expect(expanded.contains("static func forwardStatics(to type: \(type)) {"))
        #expect(expanded.contains("// Never passed on to the type, so scripted as usual: `limitSpy`."))
        #expect(!expanded.contains("init(forwardingTo"))
    }

    @Test("A class that names its fake's protocol gets the initializer, with an object when it has properties")
    func classTakesTheFake() {
        let functions = expand(
            "@GenerateSpies(forwardingTo: (any Store).self)\nfinal class SpyStore: Store {\n"
                + "    @Spied func next() -> Int\n    @Spied func sum(_ numbers: Int...)\n}"
        )
        let property = expand(
            "@GenerateSpies(forwardingTo: (any Store).self)\nfinal class SpyStore: Store {\n"
                + "    @SpiedProperty var name: String\n}"
        )

        #expect(functions.contains("init(forwardingTo __understudy_fake: some Store) {"))
        #expect(property.contains("init(forwardingTo __understudy_fake: some Store & Swift.AnyObject) {"))
    }

    @Test(
        "An actor that names its fake's protocol takes a Sendable one, unless the protocol has associated types",
        arguments: [
            ("(any Store).self", "@Spied func next() -> Int", "some Store & Swift.Sendable"),
            ("(any Store).self", "@Spied func next() async -> Int", "some Store & Swift.Sendable"),
            ("(any Store<Int>).self", "@Spied func next() -> Int", "some Store<Int>"),
            (
                "(any Store).self", "nonisolated subscript(index: Int) -> Int { @Spied get {} @Spied set {} }",
                "some Store & Swift.Sendable & Swift.AnyObject"
            ),
        ]
    )
    func actorTakesTheFake(argument: String, member: String, fake: String) {
        let expanded = expand(
            "@GenerateSpies(forwardingTo: \(argument))\npublic actor SpyStore: Store {\n    \(member)\n}"
        )

        #expect(expanded.contains("public init(forwardingTo __understudy_fake: \(fake)) {"))
    }

    @Test(
        "An actor whose fake is only awaited, or called from anywhere, keeps its own executor",
        arguments: ["@Spied func next() async -> Int", "@Spied nonisolated func next() -> Int"]
    )
    func actorKeepsItsExecutor(member: String) {
        let expanded = expand(
            "@GenerateSpies(forwardingTo: (any Store).self)\nactor SpyStore: Store {\n    \(member)\n}"
        )

        #expect(expanded.contains("init(forwardingTo"))
        #expect(!expanded.contains("unownedExecutor"))
    }

    @Test("What a class's spy calls the fake from keeps the requirement's actor, whatever its name, in an #if too")
    func classWithActors() throws {
        let source = """
            @objcMembers
            @GenerateSpies(forwardingTo: (any Ferry).self)
            final class SpyFerry: Ferry {
                @Spied @Depot @discardableResult func unload() -> Bool
                #if os(macOS)
                @MainActor
                #endif
                @Spied func greet()
                @Depot subscript(deck: String) -> Int { @Spied get {} }
                @Spied nonisolated func name() -> String
            }
            """

        let lines = expand(source).split(separator: "\n").map { line in line.drop { character in character == " " } }

        let unload = try #require(lines.firstIndex { line in line.hasPrefix("private func __understudy_unload") })
        #expect(lines[unload - 1] == "@Depot")
        #expect(!lines[unload - 2].hasPrefix("@"))
        let greet = try #require(lines.firstIndex { line in line.hasPrefix("private func __understudy_greet") })
        let condition: [Substring] = ["#if os(macOS)", "@MainActor", "#endif"]
        #expect(Array(lines[(greet - 3)..<greet]) == condition)
        let deck = try #require(lines.firstIndex { line in line.hasPrefix("private subscript(") })
        #expect(lines[deck - 1] == "@Depot")
        #expect(lines.contains { line in line.hasPrefix("return self.") && line.contains(".called.name()") })
    }

    @Test("A class that names no protocol gets no such initializer")
    func classWithNoFake() {
        let expanded = expand("@GenerateSpies\nfinal class SpyStore: Store {\n    @Spied func next() -> Int\n}")

        #expect(!expanded.contains("__understudy_fake"))
    }

    @Test("What a class's spy calls the fake from keeps the requirement's @available, in an #if too")
    func classWithAvailability() throws {
        let source = """
            @GenerateSpies(forwardingTo: (any Lighting).self)
            final class SpyLighting: Lighting {
                @Spied @available(macOS 99, *) func dim(to level: Int) -> Bool
                #if os(macOS)
                @available(macOS 98, *)
                #endif
                @Spied func flash()
                @available(macOS 97, *) subscript(room: String) -> Int { @Spied get {} }
            }
            """

        let lines = expand(source).split(separator: "\n").map { line in line.drop { character in character == " " } }

        let dim = try #require(lines.firstIndex { line in line.hasPrefix("private func __understudy_dim") })
        #expect(lines[dim - 1] == "@available(macOS 99, *)")
        let flash = try #require(lines.firstIndex { line in line.hasPrefix("private func __understudy_flash") })
        let condition: [Substring] = ["#if os(macOS)", "@available(macOS 98, *)", "#endif"]
        #expect(Array(lines[(flash - 3)..<flash]) == condition)
        let room = try #require(lines.firstIndex { line in line.hasPrefix("private subscript(") })
        #expect(lines[room - 1] == "@available(macOS 97, *)")
    }

    @Test(
        "The argument is refused where no fake can go, with what to do instead",
        arguments: refused
    )
    func refusedArguments(source: String, refusal: String) {
        let (_, diagnostics) = expanding(source)

        let expected = [refusal]
        #expect(diagnostics == expected)
    }

    // Expands the macros in `source`, which must give no diagnostic, and gives the expanded text.
    private func expand(_ source: String) -> String {
        let (expanded, diagnostics) = expanding(source)
        #expect(diagnostics.isEmpty)
        return expanded
    }

    // Expands the macros in `source`, and gives the expanded text and each diagnostic as
    // "line:column: source: message", then " (fix-it: message)" for each fix-it it offers.
    private func expanding(_ source: String) -> (String, [String]) {
        let file = Parser.parse(source: source)
        let known = BasicMacroExpansionContext.KnownSourceFile(moduleName: "TestModule", fullFilePath: "test.swift")
        let sourceFiles = [file: known]
        let context = BasicMacroExpansionContext(sourceFiles: sourceFiles)
        let macroSpecs = [
            "GenerateSpies": MacroSpec(type: GenerateSpiesMacro.self),
            "Spied": MacroSpec(type: SpiedMacro.self),
            "SpiedProperty": MacroSpec(type: SpiedPropertyMacro.self),
        ]
        let expanded = file.expand(
            macroSpecs: macroSpecs,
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
            let source = diagnostic.diagnosticID == ExpansionTests.understudyError ? "understudy.error" : "other"
            let fixIts = diagnostic.fixIts.map { fixIt in " (fix-it: \(fixIt.message.message))" }
            return "\(location.line):\(location.column): \(source): \(diagnostic.message)" + fixIts.joined()
        }
        return (expanded.description, diagnostics)
    }
}

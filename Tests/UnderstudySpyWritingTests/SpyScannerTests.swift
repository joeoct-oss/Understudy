//
//  SpyScannerTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import Testing
import UnderstudyMacros
import UnderstudySpyWriting

/// What a test author sees from the spy plugin for one module: the spy `@GenerateSpies` would
/// write for each protocol marked `// understudy:spy`, in the file for its access level, and every
/// problem at its own line.
@Suite("The spy scanner writes the macro's spy for each marked protocol, and says why at the line when it can't")
struct SpyScannerTests {
    /// The marker where it marks no protocol, each on line 1.
    static let strayMarkers = [
        "// understudy:spy\nstruct Session {}",
        "// understudy:spy\n\nprotocol Session {}",
        "let session = 1 // understudy:spy\nprotocol Session {}",
    ]

    /// Marked protocols the plugin can't reach, with the line and column of the error and how its
    /// reason starts.
    static let unreachable = [
        (
            "enum Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "struct Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "class Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "actor Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "extension Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "func make() {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "struct Shop {\n    init() {\n        // understudy:spy\n        protocol Store {}\n    }\n}", 4, 18,
            "is declared inside another declaration"
        ),
        (
            "var shop: Int {\n    // understudy:spy\n    protocol Store {}\n    return 1\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "let make = {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "// understudy:spy\nprivate protocol Store {}", 2, 18,
            "is private, so a spy in the test target can't see it"
        ),
        ("// understudy:spy\nfileprivate protocol Store {}", 2, 22, "is fileprivate"),
    ]

    /// Protocols the macro and the scanner must write the same spy for.
    static let shapes = [
        "public protocol UserStorage: Sendable {\n    func user(named name: String) async throws -> String?\n}",
        "protocol Repository {\n    associatedtype Item: Equatable\n    func item(for key: String) -> Item?\n}",
        "protocol Settings {\n    var theme: String { get set }\n    static var shared: Int { get }\n}",
        "protocol Table {\n    subscript(row: Int) -> String { get }\n    init(rows: Int)\n}",
        "protocol Ledger: Actor {\n    func add(_ amount: Int) async\n}",
        "@MainActor\nprotocol Screen {\n    func show(title: String)\n}",
    ]

    @Test("A marked protocol gets the spy @GenerateSpies writes for it", arguments: shapes)
    func markedProtocolGetsTheMacrosSpy(shape: String) {
        let spies = scan("// understudy:spy\n" + shape, nonisolated: false)

        #expect(spies.problems.isEmpty)
        #expect(tokens(ofSpiesIn: spies) == tokens(ofMacroExpansionOf: shape))
    }

    @Test("Built with Swift 6.2 or later, a spy class is nonisolated; otherwise as the macro writes it")
    func spiesAreNonisolated() {
        let shape = "protocol Clock {\n    func now() -> Int\n}"

        let nonisolated = scan("// understudy:spy\n" + shape, nonisolated: true)
        let isolated = scan("// understudy:spy\n" + shape, nonisolated: false)

        #expect(nonisolated.internalSpies.contains("nonisolated final class ClockSpy: Clock"))
        #expect(isolated.internalSpies.contains("\nfinal class ClockSpy: Clock"))
        #expect(!isolated.internalSpies.contains("nonisolated"))
        #if compiler(>=6.2)
            #expect(SpyScanner.writesNonisolatedSpies)
        #else
            #expect(!SpyScanner.writesNonisolatedSpies)
        #endif
    }

    @Test("A @MainActor protocol's spy keeps @MainActor and isn't nonisolated")
    func mainActorProtocolKeepsItsActor() {
        let spies = scan(
            "// understudy:spy\n@MainActor public protocol Screen {\n    func show()\n}",
            nonisolated: true
        )

        #expect(spies.publicSpies.contains("@MainActor\npublic final class ScreenSpy: Screen"))
        #expect(!spies.publicSpies.contains("nonisolated"))
    }

    @Test("An actor protocol's spy stays an actor, with no nonisolated")
    func actorProtocolSpyStaysAnActor() {
        let spies = scan(
            "// understudy:spy\nprotocol Ledger: Actor {\n    func add(_ amount: Int) async\n}",
            nonisolated: true
        )

        #expect(spies.internalSpies.contains("actor LedgerSpy: Ledger"))
        #expect(!spies.internalSpies.contains("nonisolated actor"))
    }

    @Test("The marker counts in the comment lines right above a protocol, a doc comment beside it")
    func markerAmongDocCommentsCounts() {
        let spies = scan(
            """
            /// Keeps tokens.
            // understudy:spy\u{20}\u{20}
            /* One per account. */
            protocol TokenCache {
                func token() -> String
            }
            """
        )

        #expect(spies.problems.isEmpty)
        let expected = ["TokenCache"]
        #expect(spies.list.marked.map(\.name) == expected)
    }

    @Test("A near miss of the marker gives no spy and a warning at the comment's line")
    func nearMissMarkerWarnsAtItsLine() {
        let spies = scan(
            """
            // Understudy: spy
            protocol First {}

            // understudy: spy
            protocol Second {}

            /// understudy:spy
            protocol Third {}
            """
        )

        #expect(spies.list.marked.isEmpty)
        let expected = [
            "Domain/Storage.swift:1:1: warning: '// Understudy: spy' looks like the spy marker, which is written "
                + "exactly `// understudy:spy`, so no spy is written for it",
            "Domain/Storage.swift:4:1: warning: '// understudy: spy' looks like the spy marker, which is written "
                + "exactly `// understudy:spy`, so no spy is written for it",
            "Domain/Storage.swift:7:1: warning: '/// understudy:spy' looks like the spy marker, which is written "
                + "exactly `// understudy:spy`, so no spy is written for it",
        ]
        #expect(spies.problems.map(\.description) == expected)
    }

    @Test(
        "The marker above anything but a protocol, or with a blank line before it, warns at that line",
        arguments: strayMarkers
    )
    func markerAboveAStructWarns(source: String) {
        let spies = scan(source)

        #expect(spies.list.marked.isEmpty)
        #expect(spies.problems.count == 1)
        #expect(spies.problems.first?.severity == .warning)
        #expect(spies.problems.first?.place.line == 1)
        #expect(spies.problems.first?.message.contains("marks the protocol on the line right below it") == true)
    }

    @Test("A marked protocol that also has @GenerateSpies gets no second spy, and a remark")
    func protocolWithTheMacroIsSkipped() {
        let spies = scan("// understudy:spy\n@GenerateSpies\nprotocol Clock {\n    func now() -> Int\n}")

        #expect(!spies.internalSpies.contains("ClockSpy"))
        let expectedNames = ["Clock"]
        #expect(spies.list.macroSpied == expectedNames)
        let expected = [
            "Domain/Storage.swift:3:10: remark: 'Clock' has @GenerateSpies, which already writes its spy, so "
                + "`// understudy:spy` writes none; remove one of the two"
        ]
        #expect(spies.problems.map(\.description) == expected)
    }

    @Test("A protocol the macro refuses gets the macro's message at its line, with the test target way out")
    func refusedProtocolNamesTheClassWayOut() {
        let spies = scan("// understudy:spy\nprotocol Counter {\n    mutating func increment()\n}")

        #expect(!spies.internalSpies.contains("CounterSpy"))
        let expected = [
            "Domain/Storage.swift:3:19: error: 'increment' is mutating; @GenerateSpies writes classes and actors. "
                + "The spy plugin can't write this spy either: remove `// understudy:spy` and write a "
                + "@GenerateSpies class or actor that conforms to 'Counter' in the test target"
        ]
        #expect(spies.problems.map(\.description) == expected)
    }

    @Test("A marked protocol inside a type, or private, is an error at its name", arguments: unreachable)
    func protocolThePluginCantReachIsAnError(source: String, line: Int, column: Int, reason: String) {
        let spies = scan(source)

        #expect(spies.list.marked.isEmpty)
        #expect(spies.problems.count == 1)
        #expect(spies.problems.first?.severity == .error)
        #expect(spies.problems.first?.place == SourcePlace(path: "Domain/Storage.swift", line: line, column: column))
        #expect(spies.problems.first?.message.hasPrefix("'Store' \(reason)") == true)
        #expect(spies.problems.first?.message.hasSuffix("conforms to 'Store' in the test target") == true)
    }

    @Test("A marked protocol inside #if gets its spy inside the same condition")
    func conditionalProtocolKeepsItsCondition() {
        let spies = scan(
            """
            #if os(macOS)
            // understudy:spy
            protocol Dock {
                func show()
            }
            #elseif os(iOS) || os(visionOS)
            #if canImport(UIKit)
            // understudy:spy
            protocol HomeScreen {
                func show()
            }
            #endif
            #else
            // understudy:spy
            protocol Console {
                func show()
            }
            #endif
            """
        )

        #expect(spies.problems.isEmpty)
        #expect(spies.internalSpies.contains("#if os(macOS)\nnonisolated final class DockSpy"))
        #expect(
            spies.internalSpies.contains(
                "#if !(os(macOS)) && (os(iOS) || os(visionOS)) && canImport(UIKit)\n"
                    + "nonisolated final class HomeScreenSpy"
            )
        )
        #expect(
            spies.internalSpies.contains(
                "#if !(os(macOS)) && !(os(iOS) || os(visionOS))\nnonisolated final class ConsoleSpy"
            )
        )
        #expect(spies.internalSpies.ranges(of: "#endif").count == 3)
    }

    @Test("Imports are copied as written, Understudy's too, attributes, kind, path and #if kept, not an access level")
    func importsAreCopiedAsWritten() {
        let spies = scan(
            """
            import struct Foundation.URL
            public import Dispatch
            @_spi(Streaming) import Media
            import Domain
            import Understudy
            @testable import Understudy
            #if canImport(FoundationNetworking)
            @preconcurrency import FoundationNetworking
            #endif

            // understudy:spy
            public protocol Downloader {
                func download(_ address: URL) async throws -> URL
            }
            """
        )

        let header = spies.publicSpies.split(separator: "\n\n")[1]
        #expect(
            header == """
                import Domain
                import Understudy
                @_spi(Streaming) import Media
                @testable import Understudy
                import Dispatch
                import struct Foundation.URL
                #if canImport(FoundationNetworking)
                @preconcurrency import FoundationNetworking
                #endif
                """
        )
    }

    @Test("Public protocols' spies go in the file with a plain import, the others in the @testable one")
    func publicAndInternalSpiesAreApart() {
        let spies = scan(
            """
            // understudy:spy
            public protocol Shared {}

            // understudy:spy
            open protocol Opened {}

            // understudy:spy
            protocol Internal {}

            // understudy:spy
            package protocol Packaged {}
            """
        )

        #expect(spies.publicSpies.contains("\nimport Domain\n"))
        #expect(spies.publicSpies.contains("class SharedSpy"))
        #expect(spies.publicSpies.contains("class OpenedSpy"))
        #expect(!spies.publicSpies.contains("InternalSpy"))
        #expect(spies.internalSpies.contains("\n@testable import Domain\n"))
        #expect(spies.internalSpies.contains("class InternalSpy"))
        #expect(spies.internalSpies.contains("class PackagedSpy"))
        #expect(!spies.internalSpies.contains("SharedSpy"))
    }

    @Test("A module with no marked protocol still gets both files, holding only a note")
    func moduleWithNoMarkGetsEmptyFiles() {
        let spies = scan("public protocol Plain {}")

        #expect(spies.publicSpies.hasPrefix("// The spies of Domain's public protocols"))
        #expect(!spies.publicSpies.contains("import"))
        #expect(spies.internalSpies.hasPrefix("// The spies of Domain's internal protocols"))
        #expect(!spies.internalSpies.contains("import"))
        #expect(spies.list == ModuleSpyList(module: "Domain", marked: [], parents: [], macroSpied: []))
    }

    @Test("A marked child of a marked parent gets the forwarding spy, and lists the parent it needs")
    func childOfMarkedParentForwards() {
        let spies = scan(
            """
            // understudy:spy
            protocol Store {
                func save()
            }

            // understudy:spy
            protocol CachedStore: Sendable, Store {
                func clear()
            }
            """
        )

        #expect(spies.problems.isEmpty)
        #expect(spies.internalSpies.contains("final class CachedStoreSpy: CachedStore, StoreSpyForwarding"))
        #expect(spies.internalSpies.contains("protocol StoreSpyForwarding: Store, AnyObject"))
        let expected = [
            ModuleSpyList.Parent(
                name: "Store",
                child: "CachedStore",
                place: SourcePlace(path: "Domain/Storage.swift", line: 7, column: 33),
                imports: [String](),
                isDeclaredInModule: true
            )
        ]
        #expect(spies.list.parents == expected)
    }

    @Test("A parent the module declares in any file, marked or not, is listed as declared there")
    func parentDeclaredInTheModuleIsListedSo() {
        let child = "import Clocks\n\n// understudy:spy\nprotocol CachedStore: Store, Ticking {}"
        let spies = SpyScanner.spies(
            of: "Domain",
            in: [
                SpySource(path: "Domain/CachedStore.swift", text: child),
                SpySource(path: "Domain/Store.swift", text: "protocol Store {}"),
            ]
        )

        let declared = spies.list.parents.map { parent in "\(parent.name) \(parent.isDeclaredInModule)" }
        let expected = ["Store true", "Ticking false"]
        #expect(declared == expected)
    }

    @Test("Only files that mention Understudy are parsed, so others can't add a problem")
    func filesWithoutTheMarkerAreSkipped() {
        let spies = SpyScanner.spies(
            of: "Domain",
            in: [
                SpySource(path: "Domain/Broken.swift", text: "protocol {{{"),
                SpySource(path: "Domain/Store.swift", text: "// understudy:spy\nprotocol Store {}"),
            ]
        )

        #expect(spies.problems.isEmpty)
        let expected = ["Store"]
        #expect(spies.list.marked.map(\.name) == expected)
    }

    @Test("A file that names @GenerateSpies without naming Understudy, through a re-export, is still read")
    func macroSpiedThroughReExportIsListed() {
        let spies = SpyScanner.spies(
            of: "Domain",
            in: [SpySource(path: "Domain/Clock.swift", text: "import TestKit\n\n@GenerateSpies\nprotocol Clock {}")]
        )

        let expected = ["Clock"]
        #expect(spies.list.macroSpied == expected)
    }

    /// The scan of one file of the module `Domain` holding `source`.
    private func scan(_ source: String, nonisolated: Bool = true) -> ModuleSpies {
        SpyScanner.spies(
            of: "Domain",
            in: [SpySource(path: "Domain/Storage.swift", text: source)],
            nonisolated: nonisolated
        )
    }

    /// The tokens of the spies the scanner wrote, in order, its notes and imports left out.
    private func tokens(ofSpiesIn spies: ModuleSpies) -> [String] {
        let file = Parser.parse(source: spies.publicSpies + "\n" + spies.internalSpies)
        return file.statements
            .filter { statement in !statement.item.is(ImportDeclSyntax.self) }
            .flatMap { statement in statement.tokens(viewMode: .sourceAccurate).map(\.text) }
    }

    /// The tokens of what `@GenerateSpies` writes next to `shape`, in order, the protocol left out.
    private func tokens(ofMacroExpansionOf shape: String) -> [String] {
        let file = Parser.parse(source: "@GenerateSpies\n" + shape)
        let context = BasicMacroExpansionContext(
            sourceFiles: [file: .init(moduleName: "Domain", fullFilePath: "Domain/Storage.swift")]
        )
        let expanded = file.expand(
            macroSpecs: ["GenerateSpies": MacroSpec(type: UnderstudyMacros.GenerateSpiesMacro.self)],
            contextGenerator: { syntax in
                BasicMacroExpansionContext(sharingWith: context, lexicalContext: syntax.allMacroLexicalContexts())
            },
            indentationWidth: .spaces(4)
        )
        let reparsed = Parser.parse(source: expanded.description)
        return reparsed.statements
            .filter { (statement: CodeBlockItemSyntax) in
                !statement.item.is(ProtocolDeclSyntax.self) || isWritten(statement)
            }
            .flatMap { statement in statement.tokens(viewMode: .sourceAccurate).map(\.text) }
    }

    /// Whether `statement` is a protocol the macro wrote, such as the forwarding protocol.
    private func isWritten(_ statement: CodeBlockItemSyntax) -> Bool {
        statement.item.as(ProtocolDeclSyntax.self)?.name.text.hasSuffix("SpyForwarding") == true
    }
}

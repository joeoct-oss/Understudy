//
//  LayoutExpansionTests.swift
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

/// How the code the macros write reads where a person meets it, in Xcode's Expand Macro: nothing
/// lays it out after them.
@Suite("Macros write code laid out by its nesting")
struct LayoutExpansionTests {
    // Together these write every kind of block the macros write: calls with and without a fake,
    // on the fake's actor, typed throws, generic answers, `inout` arguments, subscripts, static
    // spies, stream feeds, an `init` and a parent.
    private static let sources = [
        """
        @GenerateSpies
        public protocol Shop: Store, Hashable {
            var title: String { get set }
            subscript(row: Int) -> String { get set }
            func buy(_ name: String) throws(ShopError) -> Int
            func swap(_ first: inout Int, _ second: inout Int) async
            func find<Item>(_ item: Item) -> Item?
            func each<Item>(_ body: @escaping (Item) -> Item) -> [Result<Item, any Error>]
            func run(_ body: () throws -> Void) rethrows
            func prices() -> AsyncStream<Int>
            static func open(_ name: String) -> Bool
            static func offers() -> AsyncStream<Int>
        }
        """,
        """
        @GenerateSpies
        protocol Session {
            init?(user: String) throws(SessionError)
            func name() -> String
        }
        """,
        """
        @GenerateSpies
        protocol Vault: Actor {
            associatedtype Item
            func save(_ item: Item) throws(VaultError)
            func load() async -> Item?
        }
        """,
        """
        @GenerateSpies(forwardingTo: (any Shop).self)
        final class SpyShop: Shop {
            @SpiedProperty var title: String
            @Spied func buy(_ name: String) throws(ShopError) -> Int
            @Spied static func open(_ name: String) -> Bool
            subscript(row: Int) -> String { @Spied get {} @Spied set {} }
        }
        """,
    ]

    // Names of 40 characters, so a comment that holds one, or lists a few, has to wrap.
    private static let longName = String(repeating: "warehouse", count: 4) + "Desk"
    private static let longProtocolName = String(repeating: "Warehouse", count: 4) + "Desk"

    // Sources whose comments hold those names.
    private static let longNamedSources = [
        // A parent, a requirement of each kind a fake never gets, and an unscripted closure.
        """
        @GenerateSpies
        protocol \(longProtocolName): Shop {
            func \(longName)(_ \(longName)Body: () throws -> Void) rethrows -> Int
            func \(longName)Total(_ numbers: Int...) -> Int
            func \(longName)Count(_ numbers: Int...) -> Int
            static func \(longName)Open() -> AsyncStream<Int>
            static func \(longName)Sum(_ numbers: Int...) -> Int
            static func \(longName)Size(_ numbers: Int...) -> Int
        }
        """,
        // One no other protocol's spy can forward to.
        "@GenerateSpies\nprotocol \(longProtocolName) {\n    init(\(longName): Int)\n}",
        """
        enum Outer {
            enum Inner {
                @GenerateSpies(forwardingTo: (any Shop).self)
                final class SpyShop: Shop {
                    @Spied func \(longName)(_ \(longName)Body: () throws -> Void) rethrows -> Int
                    @Spied func \(longName)Total(_ numbers: Int...) -> Int
                    @Spied func \(longName)Count(_ numbers: Int...) -> Int
                }
            }
        }
        """,
    ]

    // How many spaces `line` starts with.
    private static func depth(of line: String) -> Int {
        line.prefix { character in character == " " }.count
    }

    @Test("Each line is four spaces in for every block around it", arguments: sources)
    func linesAreIndentedByTheirNesting(source: String) {
        let lines = expand(source).split(separator: "\n").map(String.init)
        // `var` because each line may open or close a block.
        var depth = 0
        for line in lines {
            let text = line.drop { character in character == " " }
            if text.hasPrefix("}") {
                depth -= 1
            }
            #expect(line.count - text.count == depth * 4, "\(line)")
            if text.hasSuffix("{") || text.hasSuffix(" in") {
                depth += 1
            }
        }
        #expect(depth == 0)
    }

    @Test("A multiline string keeps its shape, whatever line endings its file has", arguments: ["\n", "\r\n", "\r"])
    func multilineStringMovesAsOne(lineBreak: String) {
        let opening = "@GenerateSpies\nprotocol Till {\n    @available(*, deprecated, message: \"\"\"" + lineBreak
        let source = opening + "        Use close.\n        \"\"\") func shut()\n}"

        let written = expand(source).split(whereSeparator: \.isNewline).map(String.init)
        let texts = written.filter { line in line.hasSuffix("Use close.") }
        let closings = written.filter { line in line.contains("\"\"\") func shut()") }

        // The protocol's own, its spy's and the forwarding extension's.
        #expect(texts.count == 3)
        #expect(texts.map(Self.depth) == closings.map(Self.depth))
    }

    @Test("An empty line in a multiline string stays, with nothing on it")
    func emptyLineStays() {
        let source = #"""
            @GenerateSpies
            protocol Till {
                @available(*, deprecated, message: """
                    Use close.

                    It locks the drawer.
                    """) func shut()
            }
            """#

        let kept = expand(source).ranges(of: "Use close.\n\n").count

        // The protocol's own, its spy's and the forwarding extension's.
        #expect(kept == 3)
    }

    @Test("A comment that names requirements fills its lines up to column 84, and no further", arguments: [27, 28])
    func commentFillsItsLines(length: Int) {
        // The comment's own text, the backticks around the spy's name and the period take 57.
        let spyName = String(repeating: "n", count: length - 3) + "Spy"
        let source = """
            @GenerateSpies
            protocol Till {
                func open()
                func \(spyName.dropLast(3))(_ numbers: Int...)
            }
            """

        let line = "// Never passed on to the fake, so scripted as usual: `\(spyName)`.\n"
        let isOnOneLine = expand(source).contains(line)

        #expect(isOnOneLine == (length == 27))
    }

    @Test(
        "Every comment line ends by column 100, for names of 40 characters and in nested types",
        arguments: longNamedSources
    )
    func commentsFitInAHundredColumns(source: String) {
        let comments = expand(source).split(separator: "\n").filter { line in
            line.drop { character in character == " " }.hasPrefix("//")
        }

        #expect(!comments.isEmpty)
        #expect(comments.allSatisfy { comment in comment.count <= 100 })
    }

    // Expands the macros in `source`, and gives the expanded file.
    private func expand(_ source: String) -> String {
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
        #expect(context.diagnostics.isEmpty)
        return expanded.description
    }
}

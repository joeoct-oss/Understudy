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

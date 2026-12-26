//
//  SpacedErrorTypeExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import Testing
import UnderstudyMacros

/// The macros read a thrown type by its tokens, so the spaces, comments, backticks and parentheses
/// in it change nothing. These tests read the text the macros write, because swift-format would
/// take the spaces out of a double the compiler builds. `SpacedErrorTypeTests` builds the others.
@Suite("Macros read a thrown type however it is spaced")
struct SpacedErrorTypeExpansionTests {
    static let nevers = [
        "Never", "Swift.Never", "Swift . Never", "Swift /* the module */ . Never", "Swift\n.Never", "`Never`",
        "Swift.`Never`", "(Never)", "( Swift . Never )",
    ]

    static let anyErrors = [
        "any Error", "any  Error", "any /* kind of */ Error", "any Swift . Error", "(any Error)",
        "any Error & Sendable", "(any Swift.Sendable & Swift.Error)",
    ]

    @Test("A requirement that throws Never throws nothing, so its spy is a plain Spy", arguments: nevers)
    func neverThrowsNothing(thrown: String) {
        let code = expandedProtocol(
            """
            func lock() throws(\(thrown))
            subscript(row: Int) -> Int { get throws(\(thrown)) }
            """
        )

        #expect(!code.contains("ThrowingSpy"))
        #expect(!code.contains("try "))
    }

    @Test("An init that throws Never throws nothing, so its spy is a plain Spy", arguments: nevers)
    func initThatThrowsNeverThrowsNothing(thrown: String) {
        let code = expandedProtocol("init(key: Int) throws(\(thrown))")

        #expect(code.contains("initSpy"))
        #expect(!code.contains("ThrowingSpy"))
    }

    @Test("A rethrows requirement's closure that throws Never is recorded, since it can't throw", arguments: nevers)
    func closureThatThrowsNeverIsRecorded(thrown: String) {
        let code = expandedProtocol(
            "func run(_ body: () throws -> Void, then done: @escaping () throws(\(thrown)) -> Void) rethrows"
        )

        #expect(code.contains("but never calls `body`, so"))
    }

    @Test("A requirement that throws any Error rethrows as a plain throws does", arguments: anyErrors)
    func anyErrorIsAPlainThrows(thrown: String) {
        let code = expandedProtocol("func save() throws(\(thrown))")

        #expect(code.contains("ThrowingSpy"))
        #expect(!code.contains("catch"))
    }

    @Test(
        "An error type that is more than any Error is caught as written, and named in parentheses in the stop message",
        arguments: ["Shop.LogError", "any Error & Tagged", "any Sendable"]
    )
    func otherErrorIsATypedThrows(thrown: String) {
        let code = expandedProtocol("func save() throws((\(thrown)))\ninit(key: Int) throws((\(thrown)))")

        // Without the parentheses, Swift reads the `.self` after `any Error & Tagged` as that of
        // `Tagged` alone.
        let stops = code.components(separatedBy: "not \\((\(thrown)).self)").count - 1
        #expect(code.contains("catch let error as \(thrown) {"))
        #expect(stops == 2)
    }

    @Test("A stream that fails with any Error is one the test feeds", arguments: anyErrors)
    func streamThatFailsWithAnyErrorIsFed(thrown: String) {
        let code = expandedProtocol("func trades() -> AsyncThrowingStream<Int, \(thrown)>")

        #expect(code.contains("tradesFeeds"))
    }

    @Test("An autoclosure that throws its function's error type is accepted, however each is spaced")
    func autoclosureThrowsTheSameTypeSpacedApart() {
        let code = expandedProtocol(
            "func log(_ text: @autoclosure () throws(Shop . LogError) -> String) throws(Shop.LogError)"
        )

        #expect(code.contains("logSpy"))
    }

    @Test("A generic type written over two lines is named on one line in the message a wrong change stops with")
    func metatypeOverTwoLinesIsNamedOnOneLine() {
        let code = expandedProtocol("func retype<Item>(_ kind: inout Item\n    .Type)")

        // A string on one line can't hold a line break, so the spy wouldn't build with one.
        #expect(code.contains("not \\((Item.Type).self)\")"))
    }

    // The code `@GenerateSpies` writes for a protocol with `members`. Records an issue for each
    // problem the macro reports.
    private func expandedProtocol(_ members: String) -> String {
        let file = Parser.parse(source: "@GenerateSpies\nprotocol Vault {\n    \(members)\n}")
        let context = BasicMacroExpansionContext(
            sourceFiles: [file: .init(moduleName: "TestModule", fullFilePath: "test.swift")]
        )
        let expanded = file.expand(
            macroSpecs: ["GenerateSpies": MacroSpec(type: GenerateSpiesMacro.self)],
            contextGenerator: { syntax in
                BasicMacroExpansionContext(sharingWith: context, lexicalContext: syntax.allMacroLexicalContexts())
            },
            indentationWidth: .spaces(4)
        )
        #expect(context.diagnostics.map(\.message).isEmpty)
        return expanded.description
    }
}

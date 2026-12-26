//
//  WorkingFakeExpansionTests.swift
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

/// Which protocols' spies can stand in front of a working fake, and what `init(forwardingTo:)`
/// takes. Each test checks the lines that matter, never the whole expansion; what the spies do is
/// in `ProtocolSpyForwardingTests`.
@Suite("Macros write the initializer that takes a working fake")
struct WorkingFakeExpansionTests {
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
            "@GenerateSpies\nprotocol Store: Actor {\n    func next() -> Int\n}",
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
        #expect(!expanded.contains("__understudy_fake"))
    }

    // Expands the macros in `source`, which must give no diagnostic, and gives the expanded text.
    private func expand(_ source: String) -> String {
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
        #expect(context.diagnostics.isEmpty)
        return expanded.description
    }
}

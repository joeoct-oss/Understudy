//
//  RecordedConstraintExpansionTests.swift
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

/// The type a spy records a constrained value as, which tests may write out. These tests read the
/// text because Swift treats most of these types alike. `ClassConstrainedGenericTests` builds the
/// spies of the shapes that hold a class.
@Suite("Macros record a constraint that may be a class in a type Swift takes for one")
struct RecordedConstraintExpansionTests {
    /// Constraints that may be a class and nothing more, as far as the macros can tell.
    static let maybeClasses = [
        "Record", "Storage.Record", "Storage.Decodable", "`Record`", "Record & AnyObject", "Swift.AnyObject & Record",
        "CustomReflectable", "Iterable", "TestModule.Actor", "NSObjectProtocol", "LocalizedError",
    ]

    /// Constraints that can't be a class alone.
    static let others = [
        "Decodable", "Swift.Decodable", "`Decodable`", "Sendable", "AnyObject", "Collection<Int>", "Record & Tagged",
        "Hashable & AnyObject", "ExpressibleByNilLiteral", "SendableMetatype", "Copyable", "Swift.Copyable",
        "_Concurrency.Actor", "_Concurrency.AsyncSequence",
    ]

    @Test(
        "A constraint that may be a class is recorded with Copyable, which fits a class and a protocol",
        arguments: maybeClasses
    )
    func maybeClassIsRecordedWithCopyable(constraint: String) {
        let code = expandedSpy("func put<Item: \(constraint)>(_ item: Item)")

        #expect(code.contains("Spy<any \(constraint) & Swift.Copyable, "))
    }

    @Test("A constraint that can't be a class alone is recorded as it's written", arguments: others)
    func otherConstraintIsRecordedAsWritten(constraint: String) {
        let code = expandedSpy("func put<Item: \(constraint)>(_ item: Item)")

        #expect(code.contains("Spy<any \(constraint), "))
    }

    @Test("A some parameter is recorded as a generic one with its constraint is")
    func someParameterIsRecordedAsAGenericOne() {
        #expect(expandedSpy("func put(_ item: some Record)").contains("Spy<any Record & Swift.Copyable, "))
        #expect(expandedSpy("func put(_ item: some Decodable)").contains("Spy<any Decodable, "))
    }

    @Test("A some constraint in parentheses is recorded without them")
    func constraintInParenthesesIsRecordedWithoutThem() {
        #expect(expandedSpy("func put(_ item: some (Record))").contains("Spy<any Record & Swift.Copyable, "))
        #expect(expandedSpy("func put(_ item: some (Decodable))").contains("Spy<any Decodable, "))
    }

    @Test("A constraint to a type with its generic arguments named gets Copyable where Swift takes it, from 6.2")
    func genericConstraintGetsCopyableFromSwift62() {
        let code = expandedSpy("func swap<Item: Cask<Int>>(_ item: Item)")

        #if compiler(>=6.2)
            #expect(code.contains("Spy<any Cask<Int> & Swift.Copyable, "))
        #else
            #expect(code.contains("Spy<any Cask<Int>, "))
        #endif
    }

    // The code `@GenerateSpies` writes for a protocol with one `member`.
    private func expandedSpy(_ member: String) -> String {
        let file = Parser.parse(source: "@GenerateSpies\nprotocol Archive {\n    \(member)\n}")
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

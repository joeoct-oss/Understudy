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
/// `ExpansionTests.protocolNameAccepted`; `KeywordNameSpyTests` builds and calls the escaped,
/// module-named and keyword-labelled ones. `AvailabilityExpansionTests` reads the same fixtures
/// through `expand(_:)` and `fixture(_:)`.
@Suite("Macros name a protocol's spy and its parents' spies as Swift can read them")
struct ProtocolNameExpansionTests {
    @Test("A child of a protocol named in backticks takes its parent's spy under a label without them")
    func escapedParentGetsABareLabel() throws {
        let source = try Self.fixture("a protocol named in backticks, and its child")

        let (expanded, diagnostics) = Self.expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("init(dock: DockSpy)"))
    }

    @Test("A child of a parent named with its module, in backticks, labels its spy with the parent's bare name")
    func moduleQualifiedEscapedParentGetsItsOwnBareLabel() throws {
        let source = try Self.fixture("a child of a parent named with its module, in backticks")

        let (expanded, diagnostics) = Self.expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("init(dock: Harbour.DockSpy)"))
    }

    @Test("A child of a parent named with a keyword module keeps that module's backticks")
    func keywordModuleKeepsItsBackticks() throws {
        let source = try Self.fixture("a child of a parent named with a module whose name is a keyword")

        let (expanded, diagnostics) = Self.expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("`repeat`.StoreSpyForwarding"))
        #expect(code.contains("init(store: `repeat`.StoreSpy)"))
    }

    @Test("A child of a protocol nested in a type labels its spy with the protocol's own name")
    func nestedParentGetsItsOwnName() throws {
        let source = try Self.fixture("a child of a protocol nested in a type")

        let (expanded, diagnostics) = Self.expand(source)

        // The parent's own expansion makes `Account.BaseSpyForwarding` an unavailable stand-in
        // (`ExpansionTests.unforwardable`), so the compiler stops this child with that message.
        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("Account.BaseSpyForwarding"))
        #expect(code.contains("init(base: Account.BaseSpy)"))
    }

    @Test("A parent whose name is a keyword gives the child's initializer that keyword as its label")
    func keywordParentGivesAKeywordLabel() throws {
        let source = try Self.fixture("a parent whose spy's label is a keyword")

        let (expanded, diagnostics) = Self.expand(source)

        #expect(diagnostics.isEmpty)
        let code = expanded.description
        #expect(code.contains("init(class: ClassSpy)"))
    }
}

/// The expansion and fixtures `AvailabilityExpansionTests` shares.
extension ProtocolNameExpansionTests {
    /// Expands the macros in `source`, and gives the expanded file and the messages of its
    /// diagnostics.
    static func expand(_ source: String) -> (Syntax, [String]) {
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
    static func fixture(_ name: String) throws -> String {
        try #require(ExpansionTests.protocolNameAccepted.first { accepted in accepted.name == name }).source
    }
}

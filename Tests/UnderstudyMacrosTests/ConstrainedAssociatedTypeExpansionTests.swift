//
//  ConstrainedAssociatedTypeExpansionTests.swift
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

/// What a running test can't show of the spy the macro declares next to a protocol whose
/// associated types have `where` clauses: the access level of a `typealias`, a `typealias` that
/// must not exist, and a layout constraint, which a test target can't compile. How the spies
/// build and behave is in `ConstrainedAssociatedTypeTests`; the refusals are among
/// `ExpansionTests.refused`.
@Suite("Macros keep the where clauses of a protocol's associated types")
struct ConstrainedAssociatedTypeExpansionTests {
    @Test("A typealias for a fixed associated type has the protocol's access level")
    func fixedAssociatedTypeAliasHasTheProtocolsAccess() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            public protocol Register {
                associatedtype EntryID where EntryID == Int
                func entry(id: EntryID)
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("public typealias EntryID = Int"))
    }

    @Test("An associated type the same type as another one's member gets no typealias")
    func sameTypeAsAMemberGetsNoTypealias() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Nest {
                associatedtype Base: Sequence
                associatedtype Item where Item == Base.Element, Base.Element == Item
                func first() -> Item?
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(!expanded.description.contains("typealias"))
    }

    @Test("A layout constraint is kept on a generic parameter and left out on a fixed type")
    func layoutConstraintIsKeptOrLeftOut() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Buffer {
                associatedtype Storage where Storage: _Trivial
                associatedtype Width where Width == Int, Width: _Trivial
                func storage() -> Storage
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class BufferSpy<Storage>: Buffer where Storage: _Trivial {"))
    }

    // Expands the macros in `source`, and gives the expanded file and the messages of its
    // diagnostics.
    private func expand(_ source: String) -> (Syntax, [String]) {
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
}

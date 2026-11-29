//
//  ConstrainedAssociatedTypeExpansionTests.swift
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

/// The spy class the macro declares next to a protocol whose associated types have `where`
/// clauses: its generic parameters, its own `where` clause and its `typealias`es, which a running
/// test can't see. Each test checks those lines, never the whole expansion; the refusals are
/// among `ExpansionTests.refused`.
@Suite("Macros keep the where clauses of a protocol's associated types")
struct ConstrainedAssociatedTypeExpansionTests {
    @Test("An associated type's own where clause and the protocol's become the spy's where clause")
    func whereClausesBecomeTheSpysWhereClause() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Feed where Cursor: Hashable {
                associatedtype Page: Sequence where Page.Element == Post
                associatedtype Cursor where Cursor: Sendable, Cursor: Codable
                func page(after cursor: Cursor?) -> Page
            }
            """
        )

        let header =
            "final class FeedSpy<Page: Sequence, Cursor>: Feed "
            + "where Cursor: Hashable, Page.Element == Post, Cursor: Sendable, Cursor: Codable {"
        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains(header))
    }

    @Test("Self.Item in a clause or a constraint is written Item, and Self.Item.Element Item.Element")
    func selfMemberIsWrittenAsTheGenericParameter() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Catalog where Self.Item: Hashable {
                associatedtype Item: Collection
                associatedtype Tags: Collection<Self.Item> where Tags.Index == Self.Item.Element
                func tags(for item: Item) -> Tags
            }
            """
        )

        let header =
            "final class CatalogSpy<Item: Collection, Tags: Collection<Item>>: Catalog "
            + "where Item: Hashable, Tags.Index == Item.Element {"
        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains(header))
    }

    @Test("An associated type fixed to a type is a typealias, with the protocol's access, and no generic parameter")
    func fixedAssociatedTypeIsATypealias() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            public protocol Register: Sendable {
                associatedtype ID: Hashable where ID == Int
                associatedtype Entry: Identifiable where Entry.ID == ID, ID: Equatable
                func entry(id: ID) -> Entry?
            }
            """
        )

        let header =
            "public final class RegisterSpy<Entry: Identifiable & Swift.Sendable>: Register "
            + "where Entry.ID == Int {"
        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains(header))
        #expect(expanded.description.contains("{\n    public typealias ID = Int\n"))
    }

    @Test("A type fixed on the right, or to another associated type, is a typealias too")
    func typeFixedOnEitherSideIsATypealias() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Pair {
                associatedtype Left
                associatedtype Right where Right == Left
                associatedtype Count where Int == Count
                func pair(_ left: Left) -> Right
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class PairSpy<Left>: Pair {"))
        #expect(expanded.description.contains("typealias Right = Left\n\n    typealias Count = Int\n"))
    }

    @Test("A type fixed after a clause names it is written as its type there, and fixes what it reaches")
    func typeFixedLateReachesEveryClause() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Shelf {
                associatedtype Item where Item == Base.Element
                associatedtype Base: Sequence where Base == Label, Label == [Int]
                associatedtype Label
                associatedtype Box: Collection where Box.Element == Label, Box.Index == Optional<Label>
                func box() -> Box
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(
            expanded.description.contains("final class ShelfSpy<Box: Collection>: Shelf where Box.Element == [Int], ")
        )
        #expect(expanded.description.contains("typealias Item = [Int].Element\n"))
        #expect(expanded.description.contains("typealias Base = [Int]\n"))
    }

    @Test("A fixed type that could read differently next to other syntax is written in parentheses")
    func fixedTypeInParenthesesWhereItWouldReadDifferently() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Lookup {
                associatedtype Key where Key == Int?
                associatedtype Table: Collection where Table.Element == Key
                func table() -> Table
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(
            expanded.description.contains(
                "final class LookupSpy<Table: Collection>: Lookup where Table.Element == (Int?) {"
            )
        )
        #expect(expanded.description.contains("typealias Key = Int?\n"))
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

    @Test("A generic parameter the same type as another one's member stays generic")
    func sameTypeAsAMemberStaysGeneric() {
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

        let header =
            "final class NestSpy<Base: Sequence, Item>: Nest where Item == Base.Element, Base.Element == Item {"
        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains(header))
        #expect(!expanded.description.contains("typealias"))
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

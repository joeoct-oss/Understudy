//
//  StandardParentExpansionTests.swift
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

/// What a running test can't show of the spy the macro declares next to a protocol that inherits
/// `Identifiable`, `Equatable` or `Hashable`: the members it must not write, the exact members it
/// writes for equality and hashing and which ones are `nonisolated`, and that a refused `ID`
/// constraint offers no fix-it. How the spies behave, `nonisolated` reads of `id` included, is in
/// `StandardParentTests`; the refusals are among `ExpansionTests.refused`.
@Suite("Macros write the spy of a protocol with standard library parents")
struct StandardParentExpansionTests {
    /// The openings of protocols that constrain their own `ID` and declare no `id`.
    static let identityConstraints = [
        "protocol Account: Identifiable where ID == UUID {",
        "protocol Account: Identifiable where Self.ID == UUID {",
        "protocol Account: Identifiable {\n    associatedtype ID: Hashable",
        "protocol Account: Identifiable {\n    associatedtype ID = UUID",
    ]

    @Test("An Identifiable parent needs no spy: the spy writes no parent spy and no id for it")
    func identifiableParentNeedsNoSpy() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Ledger: Identifiable, Sendable {
                func entries() -> [Int]
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(!expanded.description.contains("identifiableSpy"))
        #expect(!expanded.description.contains("idSpy"))
        #expect(!expanded.description.contains("var id"))
    }

    @Test(
        "A refused constraint on the ID offers no fix-it, since only the author knows the id's type",
        arguments: identityConstraints
    )
    func refusedIdentityConstraintOffersNoFixIt(_ opening: String) {
        let (_, diagnostics) = expand("@GenerateSpies\n\(opening)\nfunc ping()\n}")

        #expect(diagnostics.count == 1)
        #expect(diagnostics.first?.message.contains("constrains the 'ID' of 'Identifiable'") == true)
        #expect(diagnostics.first?.fixIts.isEmpty == true)
    }

    @Test("A Hashable protocol's spy writes == and hash(into:) by identity, with the protocol's access")
    func hashableSpyWritesIdentityMembers() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            public protocol Price: Hashable {
                func amount() -> Int
            }
            """
        )

        let equality = """
                public static func == (left: PriceSpy, right: PriceSpy) -> Swift.Bool {
                    left === right
                }

                public func hash(into hasher: inout Swift.Hasher) {
                    hasher.combine(Swift.ObjectIdentifier(self))
                }
            }
            """
        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("public final class PriceSpy: Price {"))
        #expect(expanded.description.contains(equality))
        #expect(!expanded.description.contains("nonisolated"))
    }

    @Test("An Equatable protocol's spy writes == alone, and its forwarding extension writes neither")
    func equatableSpyWritesEqualityAlone() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Price: Equatable {
                func amount() -> Int
            }
            """
        )

        let description = expanded.description
        #expect(diagnostics.isEmpty)
        #expect(description.ranges(of: "static func ==").count == 1)
        #expect(!description.contains("hash(into"))
        #expect(description.contains("extension Price where Self: PriceSpyForwarding {"))
    }

    @Test("On an actor and under a global actor, == and hash(into:) are nonisolated")
    func isolatedSpiesWriteIdentityMembersNonisolated() {
        let (expanded, diagnostics) = expand(
            """
            @GenerateSpies
            protocol Branch: Actor, Hashable {
                func open()
            }

            @GenerateSpies
            @MainActor
            protocol Ribbon: Hashable {
                func label() -> String
            }
            """
        )

        let description = expanded.description
        #expect(diagnostics.isEmpty)
        #expect(description.contains("nonisolated static func == (left: BranchSpy, right: BranchSpy) -> Swift.Bool {"))
        #expect(description.contains("nonisolated static func == (left: RibbonSpy, right: RibbonSpy) -> Swift.Bool {"))
        #expect(description.ranges(of: "nonisolated func hash(into hasher: inout Swift.Hasher)").count == 2)
    }

    // Expands the macros in `source`, and gives the expanded file and its diagnostics.
    private func expand(_ source: String) -> (Syntax, [Diagnostic]) {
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
        return (expanded, context.diagnostics)
    }
}

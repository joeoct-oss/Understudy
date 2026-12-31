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
/// `Identifiable`, `Equatable` or `Hashable`: the members it must not write, the access of the ones
/// it writes for equality and hashing, and that a refused `ID` constraint offers no fix-it. How the
/// spies behave, `nonisolated` reads of `id` and `==` off the actor included, is in
/// `StandardParentTests` and `EquatableParentTests`; the refusals are among
/// `ExpansionTests.refused`.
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

        let description = expanded.description
        #expect(diagnostics.isEmpty)
        #expect(description.contains(#/public [a-z ]*class /#))
        #expect(description.contains("public static func =="))
        #expect(description.contains("public func hash(into"))
    }

    @Test("An Equatable protocol's spy writes no hash(into:)")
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
        #expect(!description.contains("hash(into"))
    }

    @Test("An actor and a main-actor Hashable protocol expand with no message, and conform off the main actor")
    func isolatedSpiesExpandWithNoMessage() {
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

        #expect(diagnostics.isEmpty)
        // Swift 6.0 and 6.1 can't say `nonisolated` there.
        #if compiler(>=6.2)
            #expect(expanded.description.contains("actor BranchSpy: Branch {"))
            #expect(expanded.description.contains("final class RibbonSpy: Ribbon, nonisolated Swift.Hashable {"))
        #endif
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

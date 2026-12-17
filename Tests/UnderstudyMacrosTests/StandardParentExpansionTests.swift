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
/// `Identifiable`: the members it must not write, and that a refused `ID` constraint offers no
/// fix-it. How the spies behave, `nonisolated` reads of `id` included, is in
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

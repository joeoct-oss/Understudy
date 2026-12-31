//
//  PublicMacrosTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import SwiftParser
import SwiftSyntax
import Testing

@Suite("Every public macro keeps its name and its argument labels")
struct PublicMacrosTests {
    /// The package's folder, two above this test's.
    private static let package = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test("A public macro the package declares is used in PublicMacroUses.swift, with all its labels")
    func everyPublicMacroIsUsedHere() throws {
        let declarations = MacroDeclarations()
        for source in try sources() where source.contains("public macro") {
            declarations.walk(Parser.parse(source: source))
        }
        let uses = MacroUses()
        let usesFile = Self.package.appendingPathComponent("Tests/UnderstudyPublicMacrosTests/PublicMacroUses.swift")
        uses.walk(Parser.parse(source: try String(contentsOf: usesFile, encoding: .utf8)))

        let declared = Set(declarations.names)
        let unused = declared.subtracting(uses.names).sorted()

        #expect(declared.contains("GenerateSpies(forwardingTo:)"), "The package's macros weren't found.")
        #expect(
            declared.count == declarations.names.count,
            "Two public macros have one name and the same labels, so a use here can't tell which of them it keeps."
        )
        #expect(unused.isEmpty, "PublicMacroUses.swift has no use of \(unused.joined(separator: ", ")).")
    }

    /// The text of every Swift file the package builds: those in a DocC catalog are examples.
    private func sources() throws -> [String] {
        let folder = Self.package.appendingPathComponent("Sources")
        return try FileManager.default.subpathsOfDirectory(atPath: folder.path)
            .filter { path in path.hasSuffix(".swift") && !path.contains(".docc/") }
            .map { path in try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8) }
    }
}

/// Collects the public macros a file declares, each written as `Name(label:_:)`.
private final class MacroDeclarations: SyntaxVisitor {
    /// `var` because each one the walk meets is added.
    private(set) var names: [String]

    init() {
        names = []
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: MacroDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.modifiers.contains(where: { modifier in modifier.name.tokenKind == .keyword(.public) }) {
            let labels = node.signature.parameterClause.parameters.map { parameter in "\(parameter.firstName.text):" }
            names.append("\(node.name.text)(\(labels.joined()))")
        }
        return .skipChildren
    }
}

/// Collects the macros a file uses, attached or freestanding, each written as `Name(label:_:)`.
private final class MacroUses: SyntaxVisitor {
    /// `var` because each one the walk meets is added.
    private(set) var names: Set<String>

    init() {
        names = []
        super.init(viewMode: .sourceAccurate)
    }

    /// A use inside `#if` isn't built everywhere, so it doesn't count.
    override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    override func visit(_ node: AttributeSyntax) -> SyntaxVisitorContinueKind {
        let arguments = node.arguments?.as(LabeledExprListSyntax.self) ?? []
        insert(node.attributeName.trimmedDescription, arguments)
        return .visitChildren
    }

    override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
        insert(node.macroName.text, node.arguments)
        return .visitChildren
    }

    override func visit(_ node: MacroExpansionDeclSyntax) -> SyntaxVisitorContinueKind {
        insert(node.macroName.text, node.arguments)
        return .visitChildren
    }

    private func insert(_ name: String, _ arguments: LabeledExprListSyntax) {
        let labels = arguments.map { argument in "\(argument.label?.text ?? "_"):" }
        names.insert("\(name)(\(labels.joined()))")
    }
}

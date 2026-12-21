//
//  MarkedProtocolFinder.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// Walks one source file and finds the protocols marked `// understudy:spy`, the protocols that
/// carry `@GenerateSpies`, the file's imports and every comment that looks like the marker.
final class MarkedProtocolFinder: SyntaxVisitor {
    /// A marked protocol, with the conditions it sits under and whether it is inside a type.
    struct Found {
        /// The protocol.
        let declaration: ProtocolDeclSyntax
        /// The `#if` clauses it sits under.
        let conditions: CompilationConditions
        /// Whether it is declared inside another type.
        let isNested: Bool
        /// Where its marker starts, from the start of the file.
        let marker: AbsolutePosition
    }

    /// An import of the file, as the generated file writes it, with its conditions.
    struct Import: Hashable {
        /// `import Foundation`, `@preconcurrency import Foundation` or `import struct Shared.Item`.
        let statement: String
        /// The module it imports.
        let module: String
        /// The `#if` clauses it sits under.
        let conditions: CompilationConditions
        /// Whether it names the module alone, with no attribute, kind or path inside the module.
        let isBare: Bool

        /// Whether it is `import <module>` with nothing more: no attribute, kind, path or
        /// condition.
        func isPlain(_ module: String) -> Bool {
            isBare && self.module == module && conditions.clauses.isEmpty
        }
    }

    /// The marked protocols, in file order. `var` because the walk adds each one as it finds it.
    private(set) var found: [Found] = []
    /// The protocols that carry `@GenerateSpies`, marked or not. `var` because the walk adds each
    /// one as it finds it.
    private(set) var macroSpied: [String] = []
    /// The file's top-level imports. `var` because the walk adds each one as it finds it.
    private(set) var imports: [Import] = []

    /// The `#if` clauses the walk is inside. `var` because it changes as the walk enters and leaves
    /// each clause.
    private var conditions = CompilationConditions.none
    /// How many types the walk is inside. `var` because it changes as the walk enters and leaves
    /// each type.
    private var typeDepth = 0

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    /// How many line breaks `piece` holds.
    private static func lineBreaks(in piece: TriviaPiece) -> Int {
        switch piece {
        case .newlines(let count), .carriageReturns(let count), .carriageReturnLineFeeds(let count):
            return count
        default:
            return 0
        }
    }

    /// Whether `element` is `@GenerateSpies`, written alone or with its module.
    static func isGenerateSpies(_ element: AttributeListSyntax.Element) -> Bool {
        let name = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription
        return name == "GenerateSpies" || name == "Understudy.GenerateSpies"
    }

    /// Where the marker starts, when it is one of the comment lines right above `declaration`,
    /// with no blank line between them; `nil` otherwise.
    private static func attachedMarker(of declaration: ProtocolDeclSyntax) -> AbsolutePosition? {
        // `var` because the walk goes back from the protocol, a piece at a time.
        var offset = declaration.leadingTrivia.sourceLength.utf8Length
        // `var` because it counts the line breaks since the last comment the walk passed.
        var newlines = 0
        for piece in declaration.leadingTrivia.reversed() {
            offset -= piece.sourceLength.utf8Length
            if case .lineComment(let comment) = piece, SpyMarker.isMarker(comment) {
                return declaration.position.advanced(by: offset)
            }
            // A comment starts a new line to count from; a second line break in a row is a blank
            // line, which parts the marker from the protocol.
            newlines = piece.isComment ? 0 : newlines + lineBreaks(in: piece)
            if newlines > 1 {
                return nil
            }
        }
        return nil
    }

    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        conditions = conditions.adding(node)
        return .visitChildren
    }

    override func visitPost(_: IfConfigClauseSyntax) {
        conditions = conditions.leavingClause()
    }

    override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
        // An import is always at the top level of a file, and always names a module first. It is
        // written as the file writes it, attributes, kind and whole path included, so the spy
        // sees what the protocol sees; only an access level, such as `public`, is left out.
        let module = node.path.first?.name.text ?? node.path.trimmedDescription
        let attributes = node.attributes.map { attribute in attribute.trimmedDescription + " " }.joined()
        let kind = node.importKindSpecifier.map { kind in kind.text + " " } ?? ""
        let statement = attributes + "import " + kind + node.path.trimmedDescription
        let isBare = node.attributes.isEmpty && node.importKindSpecifier == nil && node.path.count == 1
        imports.append(Import(statement: statement, module: module, conditions: conditions, isBare: isBare))
        return .skipChildren
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.attributes.contains(where: Self.isGenerateSpies) {
            macroSpied.append(node.name.text)
        }
        if let marker = Self.attachedMarker(of: node) {
            found.append(Found(declaration: node, conditions: conditions, isNested: typeDepth > 0, marker: marker))
        }
        return .skipChildren
    }

    override func visit(_: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType()
    }

    override func visitPost(_: StructDeclSyntax) {
        typeDepth -= 1
    }

    override func visit(_: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType()
    }

    override func visitPost(_: ClassDeclSyntax) {
        typeDepth -= 1
    }

    override func visit(_: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType()
    }

    override func visitPost(_: EnumDeclSyntax) {
        typeDepth -= 1
    }

    override func visit(_: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType()
    }

    override func visitPost(_: ActorDeclSyntax) {
        typeDepth -= 1
    }

    override func visit(_: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType()
    }

    override func visitPost(_: ExtensionDeclSyntax) {
        typeDepth -= 1
    }

    /// Counts one more enclosing type and walks into it.
    private func enterType() -> SyntaxVisitorContinueKind {
        typeDepth += 1
        return .visitChildren
    }
}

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
        /// The one declaration it brings in, for `import struct Shared.Item`; `nil` when it brings
        /// in the whole module.
        let declaration: String?

        /// Whether it is `import <module>` with nothing more: no attribute, kind, path or
        /// condition.
        func isPlain(_ module: String) -> Bool {
            isBare && self.module == module && conditions.clauses.isEmpty
        }
    }

    /// The marked protocols, in file order. `var` because the walk adds each one as it finds it.
    private(set) var found: [Found]
    /// The protocols that carry `@GenerateSpies`, marked or not. `var` because the walk adds each
    /// one as it finds it.
    private(set) var macroSpied: [String]
    /// The file's top-level imports. `var` because the walk adds each one as it finds it.
    private(set) var imports: [Import]

    /// The `#if` clauses the walk is inside. `var` because it changes as the walk enters and leaves
    /// each clause.
    private var conditions: CompilationConditions
    /// How many types, functions and closures the walk is inside. `var` because it changes as the
    /// walk enters and leaves each one.
    private var scopeDepth: Int

    init() {
        found = []
        macroSpied = []
        imports = []
        conditions = CompilationConditions.none
        scopeDepth = 0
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

    /// Whether `element` is an import's attribute that says what the module that holds the import
    /// does with it, not how the file sees the imported one. In a test target, `@_exported` would
    /// pass the module on to whoever imports the target, and `@_implementationOnly` clashes with a
    /// plain import of the module in the target's other files.
    private static func isAboutItsOwnModule(_ element: AttributeListSyntax.Element) -> Bool {
        ["_exported", "_implementationOnly", "_spiOnly"].contains(attributeName(of: element))
    }

    /// Whether `element` is `@GenerateSpies`, written alone or with its module, either name in
    /// backticks or not.
    static func isGenerateSpies(_ element: AttributeListSyntax.Element) -> Bool {
        ["GenerateSpies", "Understudy.GenerateSpies"].contains(attributeName(of: element))
    }

    /// The name of the attribute `element` is, without backticks, or nothing when it is an `#if`.
    private static func attributeName(of element: AttributeListSyntax.Element) -> String {
        let written = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription ?? ""
        return written.filter { character in character != "`" }
    }

    /// The conditions under which `attributes` hold `@GenerateSpies` inside an `#if`, one for
    /// each clause that holds it, nested clauses joined with `&&`; empty when none does.
    static func generateSpiesConditions(in attributes: AttributeListSyntax) -> [String] {
        attributes.compactMap { element in element.as(IfConfigDeclSyntax.self) }
            .flatMap(\.clauses)
            .flatMap { clause -> [String] in
                let none: [AttributeListSyntax.Element] = []
                let inner = clause.elements?.as(AttributeListSyntax.self) ?? AttributeListSyntax(none)
                let condition = CompilationConditions.condition(of: clause)
                let direct = inner.contains(where: isGenerateSpies) ? [condition] : []
                let nested = generateSpiesConditions(in: inner).map { deeper in "\(condition) && \(deeper)" }
                return direct + nested
            }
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
        // sees what the protocol sees; only an access level, such as `public`, and an attribute
        // about the protocol's own module are left out. The module and declaration it names are
        // kept without backticks, the way names are matched.
        let module = FunctionRequirement.unescaped(node.path.first?.name.text ?? node.path.trimmedDescription)
        // An attribute under `#if` starts and ends with a directive, which must have its line
        // to itself, so a line break comes after it and before it.
        let written = Array(node.attributes).filter { element in !Self.isAboutItsOwnModule(element) }
        let isConditional = { (index: Int) in
            written.indices.contains(index) && written[index].is(IfConfigDeclSyntax.self)
        }
        let attributes = written.indices.map { index in
            written[index].trimmedDescription + (isConditional(index) || isConditional(index + 1) ? "\n" : " ")
        }.joined()
        let kind = node.importKindSpecifier.map { kind in kind.text + " " } ?? ""
        let statement = attributes + "import " + kind + node.path.trimmedDescription
        let isBare = written.isEmpty && node.importKindSpecifier == nil && node.path.count == 1
        let named = node.path.last.map { component in FunctionRequirement.unescaped(component.name.text) }
        let declaration = node.importKindSpecifier == nil ? nil : named
        imports.append(
            Import(
                statement: statement,
                module: module,
                conditions: conditions,
                isBare: isBare,
                declaration: declaration
            )
        )
        return .skipChildren
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        // A nested protocol's spy is `Outer.NameSpy`, which no top-level parent named `Name`
        // can forward to.
        let isSpied =
            node.attributes.contains(where: Self.isGenerateSpies)
            || !Self.generateSpiesConditions(in: node.attributes).isEmpty
        if isSpied, scopeDepth == 0 {
            macroSpied.append(FunctionRequirement.unescaped(node.name.text))
        }
        if let marker = Self.attachedMarker(of: node) {
            found.append(Found(declaration: node, conditions: conditions, isNested: scopeDepth > 0, marker: marker))
        }
        return .skipChildren
    }

    override func visit(_: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: StructDeclSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: ClassDeclSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: EnumDeclSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: ActorDeclSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: ExtensionDeclSyntax) {
        scopeDepth -= 1
    }

    // Swift 6.4 also lets a protocol be declared inside a function or a closure, where no spy at
    // the top level of a file can see it.
    override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: FunctionDeclSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: InitializerDeclSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: AccessorBlockSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: ClosureExprSyntax) {
        scopeDepth -= 1
    }

    // Top-level code, as in `main.swift`, can declare a protocol inside a `do`, `if`, loop or
    // `switch` case, where it is just as local.
    override func visit(_: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: CodeBlockSyntax) {
        scopeDepth -= 1
    }

    override func visit(_: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        enterScope()
    }

    override func visitPost(_: SwitchCaseSyntax) {
        scopeDepth -= 1
    }

    /// Counts one more enclosing type, function, closure or block and walks into it.
    private func enterScope() -> SyntaxVisitorContinueKind {
        scopeDepth += 1
        return .visitChildren
    }
}

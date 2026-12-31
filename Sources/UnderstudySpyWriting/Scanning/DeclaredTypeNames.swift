//
//  DeclaredTypeNames.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftParser
import SwiftSyntax

/// The type names a test target declares at the top level of its files, so a spy it already
/// declares by hand, such as a `TokenCacheSpy` kept while moving to the plugin, isn't written
/// twice. A name declared only under `#if` keeps its conditions, so the written spy steps aside
/// only where the hand-written one is compiled. `understudy-spies test-names` finds them, and
/// passes them to `write` as lines.
///
/// - `ExpressibleByArrayLiteral`: names declared everywhere, as a test writes them.
/// - `Equatable`, `Sendable`: tests compare them, and they can cross to any task.
public struct DeclaredTypeNames: ExpressibleByArrayLiteral, Equatable, Sendable {
    /// The names declared outside any `#if`.
    public let everywhere: Set<String>
    /// The names declared only under `#if`, each with the condition of every place that declares
    /// it, such as `os(macOS)`.
    public let conditional: [String: [String]]

    /// One line per name declared everywhere, then one per conditional place, as the name, a tab
    /// and the condition, sorted.
    public var lines: [String] {
        let conditionalLines = conditional.flatMap { name, conditions in
            conditions.map { condition in name + "\t" + condition }
        }
        return (everywhere.sorted() + conditionalLines.sorted())
    }

    /// The names `everywhere` declares everywhere and `conditional` only under `#if`. A name in
    /// both counts as declared everywhere.
    public init(everywhere: Set<String>, conditional: [String: [String]] = [:]) {
        self.everywhere = everywhere
        self.conditional = conditional.filter { name, _ in !everywhere.contains(name) }
            .mapValues { conditions in Set(conditions).sorted() }
    }

    /// The names `elements`, each declared everywhere.
    public init(arrayLiteral elements: String...) {
        self.init(everywhere: Set(elements))
    }

    /// The names the lines `lines` hold, as ``lines`` writes them.
    public init(lines: [String]) {
        let parts = lines.map { line in line.split(separator: "\t", maxSplits: 1).map(String.init) }
        let everywhere = Set(parts.filter { part in part.count == 1 }.map { part in part[0] })
        let conditional = Dictionary(grouping: parts.filter { part in part.count == 2 }) { part in part[0] }
            .mapValues { group in group.map { part in part[1] } }
        self.init(everywhere: everywhere, conditional: conditional)
    }

    /// The names in those of `sources` that may declare a spy. The others can't declare a name the
    /// plugin would write, and parsing them would only slow the build.
    public static func names(whereSpiesMayBeIn sources: [SpySource]) -> Self {
        names(in: sources.filter { source in SpyDeclarationSearch.mayFindOne(in: source.text) })
    }

    /// Every top-level class, struct, enum, actor, protocol and type alias name in `sources`.
    /// A `private` or `fileprivate` one counts too: it would clash with a spy of the same name.
    public static func names(in sources: [SpySource]) -> Self {
        let finder = TopLevelTypeFinder()
        for source in sources {
            finder.walk(Parser.parse(source: source.text))
        }
        let conditional = Dictionary(grouping: finder.found.filter { found in !found.condition.isEmpty }, by: \.name)
            .mapValues { group in group.map(\.condition) }
        let everywhere = Set(finder.found.filter { found in found.condition.isEmpty }.map(\.name))
        return Self(everywhere: everywhere, conditional: conditional)
    }
}

/// Collects the names of the types declared outside any other type, each with the `#if`
/// conditions it sits under.
final class TopLevelTypeFinder: SyntaxVisitor {
    /// A name found, with the `#if` conditions it sits under.
    struct Found {
        /// The type's name.
        let name: String
        /// The `#if` clauses it sits under, outermost first; empty outside any `#if`.
        let clauses: [String]
        /// Whether it is `private` or `fileprivate`, so seen only in its own file.
        let isFileScoped: Bool
        /// Whether it is a typealias, which may name a type declared elsewhere.
        let isAlias: Bool

        /// Its conditions joined by `&&`; empty outside any `#if`.
        var condition: String {
            clauses.joined(separator: " && ")
        }
    }

    /// The names found. `var` because the walk adds each one as it finds it.
    private(set) var found: [Found]
    /// The `#if` clauses the walk is inside. `var` because it changes as the walk enters and leaves
    /// each clause.
    private var conditions: CompilationConditions

    init() {
        found = []
        conditions = CompilationConditions.none
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        conditions = conditions.adding(node)
        return .visitChildren
    }

    override func visitPost(_: IfConfigClauseSyntax) {
        conditions = conditions.leavingClause()
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, modifiers: node.modifiers)
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, modifiers: node.modifiers)
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, modifiers: node.modifiers)
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, modifiers: node.modifiers)
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, modifiers: node.modifiers)
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, modifiers: node.modifiers, isAlias: true)
    }

    override func visit(_: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    override func visit(_: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    override func visit(_: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    // A type declared in a `do`, `if`, loop or `switch` case of top-level code is local to it.
    override func visit(_: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    override func visit(_: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    /// Keeps `name` with the conditions it sits under, whether `modifiers` keep it in its file
    /// and whether it is a typealias, and skips what the type declares inside it.
    private func record(
        _ name: TokenSyntax,
        modifiers: DeclModifierListSyntax,
        isAlias: Bool = false
    ) -> SyntaxVisitorContinueKind {
        let isFileScoped = modifiers.contains { modifier in
            [.keyword(.private), .keyword(.fileprivate)].contains(modifier.name.tokenKind)
        }
        // An escaped name such as `` `StoreSpy` `` declares `StoreSpy`.
        let unescaped = name.text.filter { character in character != "`" }
        found.append(Found(name: unescaped, clauses: conditions.clauses, isFileScoped: isFileScoped, isAlias: isAlias))
        return .skipChildren
    }
}

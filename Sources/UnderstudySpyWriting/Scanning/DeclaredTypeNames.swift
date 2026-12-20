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
/// twice. `understudy-spies test-names` runs it.
public enum DeclaredTypeNames {
    /// Every top-level class, struct, enum, actor, protocol and type alias name in `sources`,
    /// sorted, each once. Names under `#if` count too.
    public static func names(in sources: [SpySource]) -> [String] {
        let finder = TopLevelTypeFinder()
        for source in sources {
            finder.walk(Parser.parse(source: source.text))
        }
        return finder.names.sorted()
    }
}

/// Collects the names of the types declared outside any other type.
private final class TopLevelTypeFinder: SyntaxVisitor {
    /// The names found. `var` because the walk adds each one as it finds it.
    private(set) var names: Set<String> = []

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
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

    /// Keeps `name`, and skips what the type declares inside it.
    private func record(_ name: TokenSyntax) -> SyntaxVisitorContinueKind {
        names.insert(name.text)
        return .skipChildren
    }
}

//
//  main.swift
//  ExpansionRecord
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import UnderstudyMacros
import UnderstudySamplesMacros

// Prints, for each Swift file given, what Understudy's macros write in it, in a stable order:
// - the whole file expanded, when it uses a macro, as the compiler would build it;
// - each string literal in it that holds a macro, as the macro tests expand it, with every
//   diagnostic: its place, message and fix-its.
// Files are read in the order given. A review aid, not a test: two records are compared with diff.
// With `--count`, prints how much code the macros write for the sources of each file instead, one
// line for each file that uses a macro; with `--check`, those lines and then, after
// "long comment: ", each comment line in the expansions that ends past column 100; with `--time`,
// how long expanding them all takes, as the median and range of 10 rounds after 3 warm-up rounds.
//
// Usage: ExpansionRecord [--count | --check | --time] [--] <file.swift>...

/// Every macro the package declares, by the name a source writes it with.
let macros: [String: MacroSpec] = [
    "GenerateSpies": MacroSpec(type: GenerateSpiesMacro.self),
    "Spied": MacroSpec(type: SpiedMacro.self),
    "SpiedProperty": MacroSpec(type: SpiedPropertyMacro.self),
    "Sample": MacroSpec(type: SampleMacro.self),
    "SampleDefault": MacroSpec(type: SampleDefaultMacro.self),
]

/// Whether `source` writes one of the macros as an attribute.
func usesMacro(_ source: String) -> Bool {
    macros.keys.contains { macro in source.contains("@" + macro) }
}

/// What the macros write for `source`, and every diagnostic they give, one per line.
func expansion(of source: String) -> (code: String, diagnostics: [String]) {
    let file = Parser.parse(source: source)
    let known = BasicMacroExpansionContext.KnownSourceFile(moduleName: "RecordedModule", fullFilePath: "source.swift")
    let sourceFiles = [file: known]
    let context = BasicMacroExpansionContext(sourceFiles: sourceFiles)
    let expanded = file.expand(
        macroSpecs: macros,
        contextGenerator: { syntax in
            BasicMacroExpansionContext(sharingWith: context, lexicalContext: syntax.allMacroLexicalContexts())
        },
        indentationWidth: .spaces(4)
    )
    let diagnostics = context.diagnostics.map { diagnostic in
        describe(diagnostic, in: context)
    }
    return (expanded.description, diagnostics)
}

/// A diagnostic as "line:column: severity: message", then one line per fix-it.
func describe(_ diagnostic: Diagnostic, in context: BasicMacroExpansionContext) -> String {
    let location = context.location(for: diagnostic.position, anchoredAt: diagnostic.node, fileName: "source.swift")
    let head = "\(location.line):\(location.column): \(diagnostic.diagMessage.severity): \(diagnostic.message)"
    let fixIts = diagnostic.fixIts.map { fixIt in
        "  fix-it: \(fixIt.message.message)"
    }
    return ([head] + fixIts).joined(separator: "\n")
}

/// The text of every string literal in `file` that has no interpolation and holds a macro.
func macroLiterals(in file: SourceFileSyntax) -> [(line: Int, text: String)] {
    let finder = LiteralFinder(viewMode: .sourceAccurate)
    finder.walk(file)
    let converter = SourceLocationConverter(fileName: "", tree: file)
    return finder.literals.compactMap { literal in
        guard let text = literal.representedLiteralValue, usesMacro(text) else {
            return nil
        }
        return (literal.startLocation(converter: converter).line, text)
    }
}

/// Collects every string literal in a tree, in source order.
final class LiteralFinder: SyntaxVisitor {
    /// The literals found so far. `var` because each visit adds one.
    var literals: [StringLiteralExprSyntax]

    /// Creates a finder that reads the tree as `viewMode` shows it, with no literals yet.
    override init(viewMode: SyntaxTreeViewMode) {
        literals = []
        super.init(viewMode: viewMode)
    }

    /// Keeps the literal, and skips what is inside it: a literal holds no other.
    override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        literals.append(node)
        return .skipChildren
    }
}

/// A source the macros expand: a whole file, or a string literal in one, with where it came from.
struct ExpandedSource {
    /// The file's path, and the literal's line after a colon.
    let place: String
    /// The Swift source the macros expand.
    let text: String
}

/// Every source in the file at `path` that uses a macro: the whole file, then each literal in it.
func sources(in path: String) throws -> [ExpandedSource] {
    let source = try String(contentsOfFile: path, encoding: .utf8)
    guard usesMacro(source) else {
        return []
    }
    let literals = macroLiterals(in: Parser.parse(source: source)).map { literal in
        ExpandedSource(place: "\(path):\(literal.line)", text: literal.text)
    }
    return [ExpandedSource(place: path, text: source)] + literals
}

/// Prints each source's expansion and its diagnostics, under a line that names the source.
func printRecord(of all: [ExpandedSource]) {
    for source in all {
        let expanded = expansion(of: source.text)
        print("=== \(source.place)")
        print(expanded.code)
        for diagnostic in expanded.diagnostics {
            print(diagnostic)
        }
    }
}

/// The number of lines in `text`.
func lineCount(_ text: String) -> Int {
    text.split(separator: "\n", omittingEmptySubsequences: false).count
}

/// The number of nodes in `text` that `counts`, nested ones included.
func count(in text: String, where counts: (Syntax) -> Bool) -> Int {
    count(in: Syntax(Parser.parse(source: text)), where: counts)
}

/// The number of nodes in `node` and everything under it that `counts`.
func count(in node: Syntax, where counts: (Syntax) -> Bool) -> Int {
    node.children(viewMode: .sourceAccurate).reduce(counts(node) ? 1 : 0) { total, child in
        total + count(in: child, where: counts)
    }
}

/// The comment lines in `code` that end past column 100, but for the ones the lint of hand-written
/// comments lets run long too: a line with a URL, and one that quotes a compiler's error. A line of
/// a string that only looks like a comment isn't one.
func longCommentLines(in code: String) -> [String] {
    let lines = code.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let long = lines.indices.filter { index in
        let text = lines[index].drop { character in character == " " }
        return lines[index].count > 100 && text.hasPrefix("//") && !text.hasPrefix("// expected-error: ")
            && !text.contains("http://") && !text.contains("https://")
    }
    // Few sources have such a line, so only those are parsed.
    let comments = long.isEmpty ? [] : commentLines(in: code)
    return long.filter { index in comments.contains(index + 1) }.map { index in lines[index] }
}

/// The numbers of the lines in `code` that start a `//` or `///` comment.
func commentLines(in code: String) -> Set<Int> {
    let tree = Parser.parse(source: code)
    let converter = SourceLocationConverter(fileName: "", tree: tree)
    let numbers = tree.tokens(viewMode: .sourceAccurate).flatMap { token in
        // `var` because each piece of trivia starts where the one before it ends.
        var position = token.position
        return token.leadingTrivia.pieces.compactMap { piece -> Int? in
            defer {
                position += piece.sourceLength
            }
            switch piece {
            case .lineComment, .docLineComment:
                return converter.location(for: position).line
            default:
                return nil
            }
        }
    }
    return Set(numbers)
}

/// Whether `node` is a declaration.
func isDeclaration(_ node: Syntax) -> Bool {
    node.is(DeclSyntax.self)
}

/// Whether `node` is an attribute that names one of the package's macros.
func isMacroUse(_ node: Syntax) -> Bool {
    node.as(AttributeSyntax.self).map { attribute in macros[attribute.attributeName.trimmedDescription] != nil }
        ?? false
}

/// How much code the macros write for the sources of one file.
struct FileCount {
    /// The file's path.
    let path: String
    /// The sources in the file that use a macro: the file itself and its string literals.
    let sources: Int
    /// The macro uses in those sources.
    let uses: Int
    /// The lines the macros add to them.
    let lines: Int
    /// The declarations the macros add to them.
    let declarations: Int
    /// The comment lines in the expanded sources that end past column 100.
    let longComments: [String]

    /// Counts what the macros write for `sources`, all from the file at `path`.
    init(path: String, sources: [ExpandedSource]) {
        let added = sources.map { source in
            let code = expansion(of: source.text).code
            let declarations = count(in: code, where: isDeclaration) - count(in: source.text, where: isDeclaration)
            return (
                lines: lineCount(code) - lineCount(source.text), declarations: declarations,
                longComments: longCommentLines(in: code)
            )
        }
        self.path = path
        self.sources = sources.count
        uses = sources.reduce(0) { total, source in total + count(in: source.text, where: isMacroUse) }
        lines = added.reduce(0) { total, written in total + written.lines }
        declarations = added.reduce(0) { total, written in total + written.declarations }
        longComments = added.flatMap(\.longComments)
    }
}

/// Prints one line for each of the files at `paths` that uses a macro: how many sources and macro
/// uses it holds, and the lines and declarations the macros add to them. With
/// `checksComments`, prints the comment lines past column 100 after them.
func printCount(of paths: [String], checksComments: Bool = false) throws {
    // `var` because the loop adds each file's.
    var longComments: [String] = []
    for path in paths {
        let found = try sources(in: path)
        guard !found.isEmpty else {
            continue
        }
        let file = FileCount(path: path, sources: found)
        print(
            "\(file.path): sources \(file.sources), macro uses \(file.uses),",
            "lines written \(file.lines), declarations written \(file.declarations)"
        )
        longComments += file.longComments
    }
    if checksComments {
        for comment in longComments {
            print("long comment: \(comment)")
        }
    }
}

/// Prints the median, fastest and slowest of 10 rounds that expand every source, after 3 rounds
/// to warm up, in milliseconds.
func printTime(of all: [ExpandedSource]) {
    let clock = ContinuousClock()
    let rounds = (0..<13).map { _ in
        clock.measure {
            for source in all {
                _ = expansion(of: source.text)
            }
        }
    }
    let kept = rounds.dropFirst(3).sorted()
    print("sources \(all.count)")
    print("median ms \(milliseconds((kept[4] + kept[5]) / 2))")
    print("fastest ms \(milliseconds(kept[0]))")
    print("slowest ms \(milliseconds(kept[9]))")
}

/// `duration` in milliseconds, to one decimal place.
func milliseconds(_ duration: Duration) -> String {
    let (seconds, attoseconds) = duration.components
    return String(format: "%.1f", Double(seconds) * 1e3 + Double(attoseconds) / 1e15)
}

let arguments = CommandLine.arguments.dropFirst()
let paths = arguments.filter { argument in !argument.hasPrefix("--") }
if arguments.contains("--count") {
    try printCount(of: paths)
} else if arguments.contains("--check") {
    try printCount(of: paths, checksComments: true)
} else if arguments.contains("--time") {
    try printTime(of: paths.flatMap(sources(in:)))
} else {
    try printRecord(of: paths.flatMap(sources(in:)))
}

//
//  ModuleScan.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftParser
import SwiftSyntax

/// How one module is scanned: each file on its own, then the files together into the generated
/// files, the list and the problems.
struct ModuleScan {
    /// The module scanned.
    let module: String
    /// The type names the test target declares itself.
    let declaredNames: DeclaredTypeNames
    /// Whether spy classes are written `nonisolated`.
    let nonisolated: Bool

    /// The generated files, the list and the problems for `sources`. Only files that may hold
    /// the marker or name `@GenerateSpies`, which a module can reach through one that re-exports
    /// Understudy, are parsed.
    func spies(in sources: [SpySource]) -> ModuleSpies {
        let files = sources.filter { source in
            SpyMarker.mayBeIn(source.text) || source.text.contains("GenerateSpies")
        }.map(scan)
        let written = files.flatMap(\.written)
        // A generated file holds every import of its spies' files, so a child sees, through
        // the file's whole imports, a module its own file imports only in part.
        let wholeImports = Dictionary(grouping: written, by: \.isPublic).mapValues { group in
            group.flatMap(\.imports).filter { found in found.declaration == nil }
        }
        let parents = written.flatMap { spy in
            let modules = Self.modules(importedWholeBy: wholeImports[spy.isPublic] ?? [], whereverIs: spy)
            return spy.parents.map { parent in Self.parent(parent, importedWholeIn: modules) }
        }
        return ModuleSpies(
            publicSpies: text(of: written.filter(\.isPublic), importing: "import \(module)", kind: "public"),
            internalSpies: text(
                of: written.filter { spy in !spy.isPublic },
                importing: "@testable import \(module)",
                kind: "internal"
            ),
            list: ModuleSpyList(
                module: module,
                marked: files.flatMap(\.marked),
                parents: Self.marking(parents, of: files.flatMap(\.marked), declaredIn: sources),
                macroSpied: files.flatMap(\.macroSpied),
                replaced: files.flatMap(\.replaced)
            ),
            problems: files.flatMap(\.problems)
        )
    }

    /// What one file gives: each marked protocol's spy or the reason it has none, and each comment
    /// that looks like the marker but marks nothing. Its problems come in the order of their lines.
    private func scan(_ source: SpySource) -> FileScan {
        let tree = Parser.parse(source: source.text)
        let converter = SourceLocationConverter(fileName: source.path, tree: tree)
        let finder = MarkedProtocolFinder()
        finder.walk(tree)
        let stray = Self.strayMarkers(in: tree, skipping: Set(finder.found.map(\.marker)), converter: converter)
        let protocols = finder.found.map { found in scan(found, imports: finder.imports, converter: converter) }
        let problems = (stray + protocols.flatMap(\.problems)).sorted { first, second in
            (first.place.line, first.place.column) < (second.place.line, second.place.column)
        }
        return FileScan(
            written: protocols.compactMap(\.written),
            marked: protocols.compactMap(\.marked),
            replaced: protocols.compactMap(\.replaced),
            macroSpied: finder.macroSpied,
            problems: problems
        )
    }

    /// One marked protocol's spy, or why it has none.
    private func scan(
        _ found: MarkedProtocolFinder.Found,
        imports: [MarkedProtocolFinder.Import],
        converter: SourceLocationConverter
    ) -> ProtocolScan {
        let declaration = found.declaration
        // An escaped name such as `` `Store` `` names `Store`, as the test target's names do.
        let name = FunctionRequirement.unescaped(declaration.name.text)
        let place = Self.place(of: declaration.name, converter: converter)
        if let problem = Self.whyNotScanned(found, at: place) {
            return .problem(problem)
        }
        let marked = ModuleSpyList.Marked(name: name, place: place, conditions: found.conditions.clauses)
        let spyName = name + spySuffix
        // A spy the test target declares wherever the protocol is compiled replaces it whole, so
        // the protocol isn't written at all, nor refused for what the macro can't write.
        guard !isReplacedWhole(spyName, compiledUnder: found.conditions.clauses) else {
            let message =
                "the test target already declares '\(spyName)', so no spy is written for '\(name)'; remove that "
                + "one to use the written spy"
            return .problem(SpyProblem(.remark, at: place, message), replaced: marked)
        }
        let spy: ProtocolSpy
        let declarations: [DeclSyntax]
        do {
            spy = try ProtocolSpy(declaration, isNested: false)
            declarations = try GenerateSpiesMacro.peers(of: declaration, isNested: false)
        } catch {
            return .problem(Self.refusal(error, of: declaration, converter: converter), marked: marked)
        }
        // `@GenerateSpies` under `#if` that spies it in every build leaves nothing to write, nor
        // to list: the check finds the macro's spy for a child that inherits it. A refusal comes
        // first, as the macro refuses it too.
        guard !isSpiedByMacroEverywhere(declaration, spyName: spyName, compiledUnder: found.conditions.clauses) else {
            let message =
                "'\(name)' has @GenerateSpies under `#if` in every build, so `\(SpyMarker.text)` writes no spy for it"
            return .problem(SpyProblem(.remark, at: place, message))
        }
        let (conditions, remarks) = stepsAside(spy, compiledUnder: found.conditions, at: place)
        let written = WrittenSpy(
            isPublic: ["public", "open"].contains(Self.accessWord(of: declaration)),
            code: conditions.wrapping(code(of: spy, declarations: declarations)),
            imports: imports,
            parents: Self.parents(of: spy, in: declaration, importing: imports, converter: converter),
            conditions: conditions
        )
        // The list keeps the conditions the spy is written under, so two modules whose spies step
        // aside for each other's @GenerateSpies never clash.
        let writtenMarking = ModuleSpyList.Marked(name: name, place: place, conditions: conditions.clauses)
        return ProtocolScan(written: written, marked: writtenMarking, replaced: nil, problems: remarks)
    }

    /// Whether the test target declares `spyName` everywhere a protocol under `clauses` is
    /// compiled: with no #if, under a condition whose `&&` parts all hold wherever the
    /// protocol's do, written in any order, or in branches that together cover every build, such
    /// as `#if FEATURE` and its `#else`.
    private func isReplacedWhole(_ spyName: String, compiledUnder clauses: [String]) -> Bool {
        if declaredNames.everywhere.contains(spyName) {
            return true
        }
        let protocolConditions = CompilationConditions.conjuncts(of: clauses)
        let handWritten = (declaredNames.conditional[spyName] ?? []).map { condition in
            let clause = [condition]
            return CompilationConditions.conjuncts(of: clause)
        }
        return CompilationConditions.alternatives(handWritten, cover: protocolConditions)
    }

    /// The spy's code: what `@GenerateSpies` writes next to the protocol, with the spy class
    /// `nonisolated` when asked and the protocol has no global actor, then the forwarding
    /// extension.
    private func code(of spy: ProtocolSpy, declarations: [DeclSyntax]) -> String {
        let peers = declarations.enumerated().map { index, declaration in
            index == 0 && nonisolated && spy.actors.isEmpty
                ? Self.nonisolated(declaration) : declaration.trimmedDescription
        }
        let extensions = [spy.forwardingExtension()?.trimmedDescription].compactMap(\.self)
        return (peers + extensions).joined(separator: "\n\n")
    }

    /// The text of one generated file: a note on where it comes from, then, when it holds any spy,
    /// its imports and its spies. The module's name has a line of the note to itself, so the note
    /// ends by column 100 for one of up to 75 characters.
    private func text(of spies: [WrittenSpy], importing moduleImport: String, kind: String) -> String {
        let note =
            "// Written by understudy-spies: the spies of the protocols marked `\(SpyMarker.text)` among\n"
            + "// \(module)'s \(kind) protocols.\n"
            + "// The build writes this file again whenever that module changes, so don't edit it.\n"
        guard !spies.isEmpty else {
            return note
        }
        // Plain imports first, then the ones under `#if`, each sorted and written once.
        // `import Understudy` is in the header already; any other import of it, such as
        // `@testable import Understudy`, is kept for what the protocol uses through it.
        let copied = { (found: MarkedProtocolFinder.Import) in found.module != module && !found.isPlain("Understudy") }
        let imports = Set(spies.flatMap(\.imports).filter(copied))
            .sorted { first, second in
                (first.conditions.clauses.count, first.statement, first.conditions.clauses.joined())
                    < (second.conditions.clauses.count, second.statement, second.conditions.clauses.joined())
            }
            .map { found in found.conditions.wrapping(found.statement) }
        let header = [moduleImport, "import Understudy"] + imports
        let body = spies.map(\.code).joined(separator: "\n\n")
        return note + "\n" + header.joined(separator: "\n") + "\n\n" + body + "\n"
    }
}

extension ModuleScan {
    /// The refusal `error` from the writer as the plugin gives it: at the code it is about when
    /// that code is in the file, else at the protocol's name, with the plugin's way out.
    private static func refusal(
        _ error: any Error,
        of declaration: ProtocolDeclSyntax,
        converter: SourceLocationConverter
    ) -> SpyProblem {
        let refusal = error as? UnderstudyError
        let node = refusal?.node.flatMap { node in node.root == Syntax(declaration).root ? node : nil }
        let place = place(of: node ?? Syntax(declaration.name), converter: converter)
        let reason = refusal.map { refusal in String(refusal.description.dropFirst("@GenerateSpies: ".count)) }
        return SpyProblem(.error, at: place, pluginAdvice(reason ?? "\(error)", for: declaration.name.text))
    }

    /// A warning at each comment that looks like the marker but marks no protocol: a near miss
    /// anywhere, or the marker itself away from a protocol.
    private static func strayMarkers(
        in tree: SourceFileSyntax,
        skipping markers: Set<AbsolutePosition>,
        converter: SourceLocationConverter
    ) -> [SpyProblem] {
        tree.tokens(viewMode: .sourceAccurate)
            .flatMap { token in
                comments(in: token.leadingTrivia, from: token.position)
                    + comments(in: token.trailingTrivia, from: token.endPositionBeforeTrailingTrivia)
            }
            .compactMap { comment, position -> SpyProblem? in
                let place = place(of: position, converter: converter)
                if SpyMarker.isNearMiss(comment) {
                    let message =
                        "'\(comment)' looks like the spy marker, which is written exactly `\(SpyMarker.text)`, so no "
                        + "spy is written for it"
                    return SpyProblem(.warning, at: place, message)
                }
                guard SpyMarker.isMarker(comment), !markers.contains(position) else {
                    return nil
                }
                let message =
                    "`\(SpyMarker.text)` marks the protocol on the line right below it, and there is none here, so "
                    + "no spy is written for it"
                return SpyProblem(.warning, at: place, message)
            }
    }

    /// The line comments in `trivia`, which starts at `start`, each with where it starts.
    private static func comments(in trivia: Trivia, from start: AbsolutePosition) -> [(String, AbsolutePosition)] {
        let pieces = Array(trivia)
        return pieces.indices.compactMap { index in
            let offset = pieces[..<index].reduce(0) { total, piece in total + piece.sourceLength.utf8Length }
            switch pieces[index] {
            case .lineComment(let comment), .docLineComment(let comment):
                return (comment, start.advanced(by: offset))
            default:
                return nil
            }
        }
    }

    /// Why `found`, whose name is at `place`, gets no spy before its requirements are read: it
    /// has `@GenerateSpies` already, or the plugin can't write its spy; `nil` when it may get one.
    private static func whyNotScanned(_ found: MarkedProtocolFinder.Found, at place: SourcePlace) -> SpyProblem? {
        let name = found.declaration.name.text
        if found.declaration.attributes.contains(where: MarkedProtocolFinder.isGenerateSpies) {
            let message =
                "'\(name)' has @GenerateSpies, which already writes its spy, so `\(SpyMarker.text)` writes none; "
                + "remove one of the two"
            return SpyProblem(.remark, at: place, message)
        }
        guard let why = whyNoSpy(for: found) else {
            return nil
        }
        return SpyProblem(.error, at: place, pluginAdvice("'\(name)' \(why)", for: name))
    }

    /// Why the plugin writes no spy for a marked protocol the macro could write; `nil` when it can.
    private static func whyNoSpy(for found: MarkedProtocolFinder.Found) -> String? {
        let access = accessWord(of: found.declaration)
        if found.isNested {
            return "is declared inside another declaration, and the spy plugin writes spies only for protocols at "
                + "the top level of a file"
        }
        if let spi = spiAttribute(of: found.declaration) {
            return "is \(spi), which a plain import of its module can't see, so a spy in the test target "
                + "can't either; write its spy by hand there, or drop \(spi)"
        }
        if ["private", "fileprivate"].contains(access) {
            return "is \(access), so a spy in the test target can't see it; make it internal or public"
        }
        return nil
    }

    /// The access modifier written on `declaration`, such as `public`; empty when there is none.
    private static func accessWord(of declaration: ProtocolDeclSyntax) -> String {
        let levels = ["open", "public", "package", "internal", "fileprivate", "private"]
        return declaration.modifiers.first { modifier in levels.contains(modifier.name.text) }?.name.text ?? ""
    }

    /// `reason` with the way out the plugin gives: write the spy by hand in the test target.
    private static func pluginAdvice(_ reason: String, for name: String) -> String {
        "\(reason). The spy plugin can't write this spy either: remove `\(SpyMarker.text)` and write a "
            + "@GenerateSpies class or actor that conforms to '\(name)' in the test target"
    }

    /// The spy class `declaration`, written `nonisolated`, so a test target's default isolation
    /// doesn't make it `MainActor`. An actor's spy stays as it is.
    private static func nonisolated(_ declaration: DeclSyntax) -> String {
        // A spy class is always `final`, so it has a first modifier to write `nonisolated` before.
        guard var spyClass = declaration.as(ClassDeclSyntax.self), let first = spyClass.modifiers.first else {
            return declaration.trimmedDescription
        }
        let modifier = DeclModifierSyntax(name: .keyword(.nonisolated), trailingTrivia: .space)
        spyClass.modifiers =
            [modifier.with(\.leadingTrivia, first.leadingTrivia)] + spyClass.modifiers.with(\.leadingTrivia, Trivia())
        return spyClass.trimmedDescription
    }

    /// Where `node` starts.
    static func place(of node: some SyntaxProtocol, converter: SourceLocationConverter) -> SourcePlace {
        place(of: node.positionAfterSkippingLeadingTrivia, converter: converter)
    }

    /// Where `position` is.
    private static func place(of position: AbsolutePosition, converter: SourceLocationConverter) -> SourcePlace {
        let location = converter.location(for: position)
        return SourcePlace(path: location.file, line: location.line, column: location.column)
    }
}

//
//  WriteCommand.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudySpyWriting

/// `write`: scans one module and writes its two spy files and its list.
struct WriteCommand {
    /// The module's name.
    let module: String
    /// The response file listing the module's Swift files.
    let sources: String
    /// The file of type names the test target declares.
    let testNames: String
    /// Where the public protocols' spies go.
    let publicSpies: String
    /// Where the internal protocols' spies go.
    let internalSpies: String
    /// Where the list for `check` goes.
    let list: String
    /// The `#if` condition the spies are written under, when the test target links the module for
    /// some platforms only.
    let condition: String?

    /// The command with `options`.
    init(_ options: CommandOptions) throws {
        module = try options.value("--module")
        sources = try options.value("--sources")
        testNames = try options.value("--test-names")
        publicSpies = try options.value("--public-spies")
        internalSpies = try options.value("--internal-spies")
        list = try options.value("--list")
        condition = options.values["--when"]
    }

    /// Writes the three files, each only when its content changes, and gives the problems found.
    /// When it can't read its inputs, it writes them with no spies before it throws, so the build
    /// still finds every file it named.
    func run() throws -> [SpyProblem] {
        let spies: ModuleSpies
        // `spies` as they are written, for what each way out of this method saves.
        let compiled = { (spies: ModuleSpies) in condition.map(spies.compiled(when:)) ?? spies }
        do {
            let lines = try CommentFile.content(of: testNames).split(whereSeparator: \.isNewline).map(String.init)
            let names = DeclaredTypeNames(lines: lines)
            let files = try ResponseFile.sources(listedIn: sources, toFind: "`// understudy:spy` in \(module)")
            spies = compiled(SpyScanner.spies(of: module, in: files, skipping: names))
        } catch {
            let noSources = [SpySource]()
            // Best effort: the read error is the one to report, even if this write fails too.
            try? save(compiled(SpyScanner.spies(of: module, in: noSources)))
            throw error
        }
        try save(spies)
        return spies.problems
    }

    /// Writes the spy files and the list of `spies`.
    private func save(_ spies: ModuleSpies) throws {
        try OutputFile.write(Data(spies.publicSpies.utf8), to: publicSpies)
        try OutputFile.write(Data(spies.internalSpies.utf8), to: internalSpies)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(spies.list) + Data("\n".utf8)
        try OutputFile.write(CommentFile.data(holding: json), to: list)
    }
}

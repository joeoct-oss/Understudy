//
//  TestNamesCommand.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudySpyWriting

/// `test-names`: writes the type names the test target declares.
struct TestNamesCommand {
    /// The response file listing the test target's Swift files.
    let sources: String
    /// Where the names go.
    let output: String

    /// The command with `options`.
    init(_ options: CommandOptions) throws {
        sources = try options.value("--sources")
        output = try options.value("--output")
    }

    /// Writes the names, one a line in a comment, only when they differ from the file's, so an
    /// edit to a test that declares no new type leaves the file's time alone and no `write` runs
    /// again. When it can't read the test target's files it writes no names, so the build still
    /// finds the file, and throws.
    func run() throws -> [SpyProblem] {
        let names: DeclaredTypeNames
        do {
            names = DeclaredTypeNames.names(in: try ResponseFile.sources(listedIn: sources))
        } catch {
            // Best effort: the read error is the one to report, even if this write fails too.
            try? writeIfChanged(CommentFile.data(holding: Data()))
            throw error
        }
        try writeIfChanged(CommentFile.data(holding: Data(names.lines.map { line in line + "\n" }.joined().utf8)))
        return []
    }

    /// Writes `data` to the output unless the file already holds it. Only a missing output counts
    /// as changed: one that can't be read throws, so it is never overwritten unread.
    private func writeIfChanged(_ data: Data) throws {
        let file = URL(fileURLWithPath: output)
        if FileManager.default.fileExists(atPath: output) {
            guard try Data(contentsOf: file) != data else {
                return
            }
        }
        try data.write(to: file, options: .atomic)
    }
}

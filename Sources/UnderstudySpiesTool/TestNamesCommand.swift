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
    /// again.
    func run() throws -> [SpyProblem] {
        let names = DeclaredTypeNames.names(in: try ResponseFile.sources(listedIn: sources))
        let data = CommentFile.data(holding: Data(names.lines.map { line in line + "\n" }.joined().utf8))
        let file = URL(fileURLWithPath: output)
        if (try? Data(contentsOf: file)) != data {
            try data.write(to: file, options: .atomic)
        }
        return []
    }
}

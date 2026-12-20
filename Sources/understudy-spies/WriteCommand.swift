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

    /// The command with `options`.
    init(_ options: CommandOptions) throws {
        module = try options.value("--module")
        sources = try options.value("--sources")
        testNames = try options.value("--test-names")
        publicSpies = try options.value("--public-spies")
        internalSpies = try options.value("--internal-spies")
        list = try options.value("--list")
    }

    /// Writes the three files, always, and gives the problems found.
    func run() throws -> [SpyProblem] {
        let names = Set(try CommentFile.content(of: testNames).split(whereSeparator: \.isNewline).map(String.init))
        let spies = SpyScanner.spies(of: module, in: try ResponseFile.sources(listedIn: sources), skipping: names)
        try spies.publicSpies.write(toFile: publicSpies, atomically: true, encoding: .utf8)
        try spies.internalSpies.write(toFile: internalSpies, atomically: true, encoding: .utf8)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(spies.list) + Data("\n".utf8)
        try CommentFile.data(holding: json).write(to: URL(fileURLWithPath: list), options: .atomic)
        return spies.problems
    }
}

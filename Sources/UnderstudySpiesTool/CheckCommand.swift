//
//  CheckCommand.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudySpyWriting

/// `check`: checks every module's list together.
struct CheckCommand {
    /// The response file listing every module's list.
    let lists: String
    /// The empty Swift file it leaves for the build, written only when it is missing or differs.
    let output: String

    /// The command with `options`.
    init(_ options: CommandOptions) throws {
        lists = try options.value("--lists")
        output = try options.value("--output")
    }

    /// Writes the empty file, which makes the build run the check, and gives the problems across
    /// the modules. It writes the file first, so the build finds it even when a list can't be read.
    func run() throws -> [SpyProblem] {
        let note = "// Checked by understudy-spies: the spies of every tested module, together. Empty on purpose.\n"
        try OutputFile.write(Data(note.utf8), to: output)
        let decoder = JSONDecoder()
        let read = try ResponseFile.lines(of: lists).map { path in
            try decoder.decode(ModuleSpyList.self, from: Data(try CommentFile.content(of: path).utf8))
        }
        return SpyListCheck.problems(in: read)
    }
}

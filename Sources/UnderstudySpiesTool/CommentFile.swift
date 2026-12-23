//
//  CommentFile.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A Swift file that holds nothing but line comments: how the tool's commands pass their lists
/// to each other. The build adds every file a build command writes to the test target, as a
/// source when it ends in `.swift` and as a resource otherwise, so a list kept in comments adds no
/// code and no resource bundle to the test target. Each line of what it holds is a line comment
/// of its own, so no text it holds, such as a `/*` in a path, can end or open a comment.
public enum CommentFile {
    /// The first line, for a person who opens the file.
    public static let note = "// Written by understudy-spies for its own commands. Don't edit it.\n"
    /// What starts each line of what it holds.
    static let linePrefix = "// "

    /// The file's bytes, holding `content`, whose lines each end with a line break.
    public static func data(holding content: Data) -> Data {
        let lines = content.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).dropLast()
        return lines.reduce(Data(note.utf8)) { file, line in
            file + Data(linePrefix.utf8) + line + Data("\n".utf8)
        }
    }

    /// What the file at `path` holds: its lines after the note, without their comment marks.
    public static func content(of path: String) throws -> String {
        let text = try String(contentsOfFile: path, encoding: .utf8)
        guard text.hasPrefix(note) else {
            throw CommentFileError(path: path)
        }
        let lines = text.dropFirst(note.count).split(separator: "\n", omittingEmptySubsequences: false).dropLast()
        guard lines.allSatisfy({ line in line.hasPrefix(linePrefix) }) else {
            throw CommentFileError(path: path)
        }
        return lines.map { line in line.dropFirst(linePrefix.count) + "\n" }.joined()
    }
}

/// A file passed as a list that isn't one the tool wrote.
struct CommentFileError: Error, CustomStringConvertible {
    /// The file.
    let path: String

    var description: String {
        "\(path) isn't a list understudy-spies wrote"
    }
}

//
//  CommentFile.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A Swift file that holds nothing but a comment: how the tool's commands pass their lists to each
/// other. The build adds every file a build command writes to the test target, as a source when it
/// ends in `.swift` and as a resource otherwise, so a list kept in a comment adds no code and no
/// resource bundle to the test target.
///
/// What it holds must never contain the comment's end: type names can't, and `JSONEncoder` writes
/// each `/` as `\/`.
enum CommentFile {
    /// The first line, for a person who opens the file.
    static let note = "// Written by understudy-spies for its own commands. Don't edit it.\n"
    /// Where what it holds starts.
    static let opening = "/*\n"
    /// Where what it holds ends.
    static let closing = "*/\n"

    /// The file's bytes, holding `content`, which ends with a line break.
    static func data(holding content: Data) -> Data {
        Data((note + opening).utf8) + content + Data(closing.utf8)
    }

    /// What the file at `path` holds.
    static func content(of path: String) throws -> String {
        let text = try String(contentsOfFile: path, encoding: .utf8)
        guard
            let start = text.range(of: opening),
            let end = text.range(of: closing, options: .backwards),
            start.upperBound <= end.lowerBound
        else {
            throw CommentFileError(path: path)
        }
        return String(text[start.upperBound..<end.lowerBound])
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

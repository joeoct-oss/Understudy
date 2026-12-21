//
//  SpyMarker.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The comment that asks for a protocol's spy, `// understudy:spy`, and the ones that look like a
/// try at it.
enum SpyMarker {
    /// The marker, as it must be written.
    static let text = "// understudy:spy"

    /// Whether `comment`, a line comment, is the marker: exactly the marker, with nothing but
    /// spaces after it.
    static func isMarker(_ comment: String) -> Bool {
        trimmingTrailingSpaces(comment) == text
    }

    /// Whether `comment` looks like the marker but isn't it, such as `// Understudy: spy` or
    /// `/// understudy:spy`: the same words once the slashes, spaces and letter case are set aside.
    static func isNearMiss(_ comment: String) -> Bool {
        let words = comment.drop { character in character == "/" }.filter { character in !character.isWhitespace }
        return words.lowercased() == "understudy:spy" && !isMarker(comment)
    }

    /// Whether `text` may hold the marker or a near miss, so a file without one is never parsed:
    /// spaces set aside, as `isNearMiss` sets them aside, so `// under study:spy` is read too.
    static func mayBeIn(_ text: String) -> Bool {
        text.lowercased().filter { character in !character.isWhitespace }.contains("understudy")
    }

    /// `comment` without the spaces and tabs at its end.
    private static func trimmingTrailingSpaces(_ comment: String) -> String {
        let trailing = comment.reversed().prefix { character in character == " " || character == "\t" }
        return String(comment.dropLast(trailing.count))
    }
}

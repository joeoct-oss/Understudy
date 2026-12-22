//
//  ManifestQuotes.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The quotes around a text in a manifest: plain, raw (`#"Domain"#`), or on several lines.
struct ManifestQuotes {
    /// The characters that start the text.
    private let opening: String
    /// The characters that end it.
    private let closing: String
    /// The characters that start an escape in it: a backslash and the `#`s of a raw text.
    private let escape: String
    /// Whether the text is on several lines.
    private let isMultiline: Bool

    /// The quotes that start `text`, or none when it starts with something else.
    init?(opening text: Substring) {
        let pounds = String(text.prefix { character in character == "#" })
        let quoted = text.dropFirst(pounds.count)
        guard quoted.first == "\"" else {
            return nil
        }
        // Three quotes start a text on several lines only at the end of their line: `#"""#` is a
        // raw text that holds one quote.
        let restOfLine = quoted.dropFirst(3).drop { character in character.isWhitespace && !character.isNewline }
        isMultiline = quoted.hasPrefix("\"\"\"") && restOfLine.first?.isNewline == true
        let marks = isMultiline ? "\"\"\"" : "\""
        opening = pounds + marks
        closing = marks + pounds
        escape = "\\" + pounds
    }

    /// Drops what an escape stands before: one character, or a whole interpolation with the texts
    /// and comments inside it.
    private static func dropEscaped(from rest: inout Substring) {
        // `var` because each bracket goes one deeper or comes back.
        var depth = 0
        repeat {
            if depth > 0, let afterComment = rest.afterComment {
                rest = afterComment
            } else if depth > 0, let quotes = ManifestQuotes(opening: rest) {
                _ = quotes.takeText(from: &rest)
            } else if let character = rest.popFirst() {
                depth += ManifestToken.symbol(character).depthChange
            }
        } while depth > 0 && !rest.isEmpty
    }

    /// Takes the text in these quotes off the front of `rest`, quotes included. One with an escape
    /// or an interpolation, or on several lines, gives a symbol instead, so the argument it is in
    /// reads as unreadable.
    func takeText(from rest: inout Substring) -> ManifestToken {
        rest = rest.dropFirst(opening.count)
        // `var` because each character read is added.
        var text = ""
        // `var` because an escape anywhere in the text decides it.
        var isPlain = !isMultiline
        while !rest.isEmpty, !rest.hasPrefix(closing) {
            if rest.hasPrefix(escape) {
                isPlain = false
                rest = rest.dropFirst(escape.count)
                Self.dropEscaped(from: &rest)
            } else {
                text.append(rest.removeFirst())
            }
        }
        rest = rest.dropFirst(closing.count)
        return isPlain ? .quoted(text) : .symbol("\\")
    }
}

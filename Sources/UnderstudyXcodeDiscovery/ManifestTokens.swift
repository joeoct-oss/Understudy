//
//  ManifestTokens.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A part of a manifest's text: a word, a text in quotes, or a symbol.
///
/// - `Equatable`: a reader looks for a given symbol.
enum ManifestToken: Equatable {
    /// A name or number, such as `target`.
    case word(String)
    /// A text in quotes, without them.
    case quoted(String)
    /// Any other character.
    case symbol(Character)

    /// The text in quotes, when this is one.
    var text: String? {
        guard case .quoted(let text) = self else {
            return nil
        }
        return text
    }

    /// How many brackets deeper the token goes: 1 for an opening one, -1 for a closing one.
    var depthChange: Int {
        switch self {
        case .symbol("("), .symbol("["), .symbol("{"):
            1
        case .symbol(")"), .symbol("]"), .symbol("}"):
            -1
        default:
            0
        }
    }

    /// Whether a statement can start with the token, such as a name or the `#` of an `#if`.
    var startsStatement: Bool {
        switch self {
        case .word("else"), .word("as"):
            false
        case .word, .symbol("#"):
            true
        default:
            false
        }
    }

    /// Whether a value can end with the token: a name, a text or a closing bracket. After a word
    /// such as `if` or `try` the value goes on.
    var endsValue: Bool {
        switch self {
        case .word("if"), .word("else"), .word("switch"), .word("try"), .word("await"), .word("as"):
            false
        case .word, .quoted, .symbol(")"), .symbol("]"), .symbol("}"):
            true
        case .symbol:
            false
        }
    }
}

/// Splits a manifest's text into tokens, comments and spaces left out.
struct ManifestTokens {
    /// The tokens, in order.
    let tokens: [ManifestToken]

    /// The tokens of `text`.
    init(text: String) {
        // `var` because reading takes each token off the front of the rest.
        var rest = text[...]
        // `var` because each token read is added.
        var tokens: [ManifestToken] = []
        while let first = rest.first {
            if let afterComment = rest.afterComment {
                rest = afterComment
            } else if first.isWhitespace {
                rest.removeFirst()
            } else if let quotes = ManifestQuotes(opening: rest) {
                tokens.append(quotes.takeText(from: &rest))
            } else if first.isWordCharacter {
                let word = rest.prefix(while: \.isWordCharacter)
                tokens.append(.word(String(word)))
                rest = rest.dropFirst(word.count)
            } else {
                tokens.append(.symbol(rest.removeFirst()))
            }
        }
        self.tokens = tokens
    }
}

extension Substring {
    /// What follows the comment the text starts with, or none when it starts with something else.
    var afterComment: Substring? {
        if hasPrefix("//") {
            drop { character in !character.isNewline }
        } else if hasPrefix("/*") {
            afterBlockComment
        } else {
            nil
        }
    }

    /// What follows the block comment the text starts with. Swift's block comments nest.
    private var afterBlockComment: Substring {
        // `var` because reading takes each character off the front of the rest.
        var rest = self
        // `var` because a comment inside the comment goes one deeper.
        var depth = 0
        repeat {
            if rest.hasPrefix("*/") {
                depth -= 1
                rest = rest.dropFirst(2)
            } else if rest.hasPrefix("/*") {
                depth += 1
                rest = rest.dropFirst(2)
            } else {
                rest = rest.dropFirst()
            }
        } while depth > 0 && !rest.isEmpty
        return rest
    }
}

extension Character {
    /// Whether the character can be part of a name or number.
    fileprivate var isWordCharacter: Bool {
        isLetter || isNumber || self == "_"
    }
}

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
    /// A text in plain quotes, without them.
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
            if rest.hasPrefix("//") {
                rest = rest.drop { character in !character.isNewline }
            } else if rest.hasPrefix("/*") {
                rest = Self.afterBlockComment(rest)
            } else if first.isWhitespace {
                rest.removeFirst()
            } else if first == "\"" {
                tokens.append(Self.takeQuoted(from: &rest))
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

    /// What follows the block comment that starts `text`. Swift's block comments nest.
    private static func afterBlockComment(_ text: Substring) -> Substring {
        // `var` because reading takes each character off the front of the rest.
        var rest = text.dropFirst(2)
        // `var` because a comment inside the comment goes one deeper.
        var depth = 1
        while depth > 0, !rest.isEmpty {
            if rest.hasPrefix("*/") {
                depth -= 1
                rest = rest.dropFirst(2)
            } else if rest.hasPrefix("/*") {
                depth += 1
                rest = rest.dropFirst(2)
            } else {
                rest = rest.dropFirst()
            }
        }
        return rest
    }

    /// Takes the text in quotes that starts `rest`. One with an escape or an interpolation gives a
    /// symbol instead, so the argument it is in reads as unreadable.
    private static func takeQuoted(from rest: inout Substring) -> ManifestToken {
        rest.removeFirst()
        // `var` because each character read is added.
        var text = ""
        // `var` because an escape anywhere in the text decides it.
        var isPlain = true
        while let character = rest.popFirst(), character != "\"" {
            // The character after an escape is part of the text, a quote included.
            if character == "\\" {
                isPlain = false
                _ = rest.popFirst()
            }
            text.append(character)
        }
        return isPlain ? .quoted(text) : .symbol("\\")
    }
}

extension Character {
    /// Whether the character can be part of a name or number.
    fileprivate var isWordCharacter: Bool {
        isLetter || isNumber || self == "_"
    }
}

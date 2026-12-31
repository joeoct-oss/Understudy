//
//  SpyDeclarationSearch.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Tells, from a file's bytes alone, whether it may declare a type whose name ends in `Spy`, so
/// `test-names` parses only those files. Parsing takes most of the tool's time, and most test files
/// use spies and declare none.
///
/// It may say yes for a file that declares none, which is only parsed for nothing, and never no for
/// one that does, unless the name is a raw identifier with a space in it: where a comment or a line
/// break of any kind comes before the name, it doesn't look further.
enum SpyDeclarationSearch {
    /// The words a type's name comes after.
    private static let keywords = ["class", "struct", "enum", "actor", "protocol", "typealias"]
        .map { keyword in Array(keyword.utf8) }

    /// The end of a spy's name.
    private static let suffix = Array(spySuffix.utf8)

    /// Whether `text` may declare such a type.
    static func mayFindOne(in text: String) -> Bool {
        // `var` because reading a string's bytes in place can move them together first.
        var text = text
        return text.withUTF8 { bytes in
            bytes.indices.contains { index in
                bytes[index] == suffix[0] && endsName(at: index, in: bytes) && mayBeDeclared(at: index, in: bytes)
            }
        }
    }

    /// Whether a name ends with the suffix that starts at `start`.
    private static func endsName(at start: Int, in bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        let end = start + suffix.count
        return end <= bytes.count && bytes[start..<end].elementsEqual(suffix)
            && (end == bytes.count || !isInName(bytes[end]))
    }

    /// Whether the name that holds the byte at `position` may come after one of the keywords.
    private static func mayBeDeclared(at position: Int, in bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        let beforeName = bytes[..<position].lastIndex { byte in !isInName(byte) && byte != UInt8(ascii: "`") }
        let blanks = [UInt8(ascii: " "), UInt8(ascii: "\t")]
        let wordEnd = beforeName.flatMap { place in
            bytes[...place].lastIndex { byte in !blanks.contains(byte) }
        }
        // Nothing before the name is no declaration.
        guard let wordEnd else {
            return false
        }
        guard isInName(bytes[wordEnd]) else {
            // A form feed and a vertical tab are blanks to Swift too.
            return [UInt8(ascii: "/"), UInt8(ascii: "\n"), UInt8(ascii: "\r"), 0x0B, 0x0C].contains(bytes[wordEnd])
        }
        let beforeWord = bytes[..<wordEnd].lastIndex { byte in !isInName(byte) }
        let word = bytes[(beforeWord.map { place in place + 1 } ?? 0)...wordEnd]
        return keywords.contains { keyword in word.elementsEqual(keyword) }
    }

    /// Whether `byte` can be part of a name. Every byte of a character past ASCII counts.
    private static func isInName(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
            UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), 0x80...:
            return true
        default:
            return false
        }
    }
}

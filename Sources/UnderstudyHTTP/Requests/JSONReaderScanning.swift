//
//  JSONReaderScanning.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The reads that look at every byte. They are plain loops, because a test target is built in
/// debug, where a closure or a set asked for each byte of a 100 KB body takes tens of milliseconds.
extension JSONReader {
    /// The bytes from `start` that a string holds as they are: where they end, which is at its
    /// closing quote, a backslash, a control character or the end of the body, and whether each is
    /// ASCII.
    func plainRun(from start: Int) -> (end: Int, isASCII: Bool) {
        // `var` because each byte passed moves it on.
        var position = start
        // `var` because each byte passed adds its bits.
        var bits: UInt8 = 0
        while position < bytes.count {
            let next = bytes[position]
            if next == UInt8(ascii: "\"") || next == UInt8(ascii: "\\") || next < 0x20 {
                break
            }
            bits |= next
            position += 1
        }
        return (position, bits < 0x80)
    }

    /// The text of the ASCII bytes from `start` up to `end`.
    func asciiText(from start: Int, to end: Int) -> String? {
        String(bytes: bytes[start..<end], encoding: .ascii)
    }

    /// The position of the first byte at or after `start` that isn't whitespace.
    func skipWhitespace(from start: Int) -> Int {
        // `var` because each byte passed moves it on.
        var position = start
        // Space, tab, line feed and carriage return are all JSON allows between values.
        while position < bytes.count,
            bytes[position] == 0x20 || bytes[position] == 0x0A || bytes[position] == 0x0D || bytes[position] == 0x09
        {
            position += 1
        }
        return position
    }

    /// The position of the first byte at or after `start` that isn't a decimal digit.
    func skipDigits(from start: Int) -> Int {
        // `var` because each byte passed moves it on.
        var position = start
        while position < bytes.count, bytes[position] >= UInt8(ascii: "0"), bytes[position] <= UInt8(ascii: "9") {
            position += 1
        }
        return position
    }

    /// The byte at `position`, or `nil` past the end.
    func byte(at position: Int) -> UInt8? {
        position < bytes.count ? bytes[position] : nil
    }
}

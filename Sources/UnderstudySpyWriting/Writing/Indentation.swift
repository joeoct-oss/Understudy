//
//  Indentation.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The writer lays its code out itself, a block at a time, because nothing does it afterwards:
/// `@GenerateSpies` turns swift-syntax's layout step off, and the spy plugin never had one.
extension String {
    /// The text one level further in, as the inside of a block. Every line moves by the same four
    /// spaces, so what a person wrote over several lines keeps its shape. An empty line stays
    /// empty. A break copied from a file saved with Windows line endings is one character, `\r\n`,
    /// and counts too: a multiline string with one line left behind doesn't compile.
    var indented: String {
        lines.map { line in line.isEmpty ? "" : "    " + line }
            .joined(separator: "\n")
    }

    /// The lines of the text, without their breaks. They are found by bytes, because the macros and
    /// the spy plugin's tool run in debug, where finding them by characters was a third of the
    /// tool's work. Only a text with a Windows break needs its characters.
    private var lines: [Substring] {
        guard utf8.contains(UInt8(ascii: "\r")) else {
            return utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).map(Substring.init)
        }
        return split(omittingEmptySubsequences: false) { character in ["\n", "\r\n", "\r"].contains(character) }
    }
}

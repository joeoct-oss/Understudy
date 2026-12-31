//
//  Indentation.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// `@Sample` lays its code out itself, a block at a time, because it turns swift-syntax's layout
/// step off. `UnderstudySpyWriting` has the same lines: a library of its own for them would be one
/// more module in every build of a test target.
extension String {
    /// The text one level further in, as the inside of a block. Every line moves by the same four
    /// spaces, so what a person wrote over several lines keeps its shape. An empty line stays
    /// empty. A break copied from a file saved with Windows line endings is one character, `\r\n`,
    /// and counts too: a multiline string with one line left behind doesn't compile.
    var indented: String {
        split(omittingEmptySubsequences: false) { character in ["\n", "\r\n", "\r"].contains(character) }
            .map { line in line.isEmpty ? "" : "    " + line }
            .joined(separator: "\n")
    }
}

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
    /// empty.
    var indented: String {
        split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.isEmpty ? "" : "    " + line }
            .joined(separator: "\n")
    }
}

//
//  ResponseFile.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudySpyWriting

/// Reads response files: one path a line.
enum ResponseFile {
    /// The non-empty lines of the file at `path`.
    static func lines(of path: String) throws -> [String] {
        try String(contentsOfFile: path, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
    }

    /// The source files the response file at `path` lists, read.
    static func sources(listedIn path: String) throws -> [SpySource] {
        try lines(of: path).map { file in
            SpySource(path: file, text: try String(contentsOfFile: file, encoding: .utf8))
        }
    }
}

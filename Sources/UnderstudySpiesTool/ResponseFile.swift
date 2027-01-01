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

    /// The source files the response file at `path` lists, read to look for `wanted` in them. One
    /// that can't be read throws `UnreadableSource`, which names it.
    static func sources(listedIn path: String, toFind wanted: String) throws -> [SpySource] {
        try lines(of: path).map { file in try source(at: file, toFind: wanted) }
    }

    /// The source file at `path`.
    private static func source(at path: String, toFind wanted: String) throws -> SpySource {
        let bytes: Data
        do {
            bytes = try Data(contentsOf: URL(fileURLWithPath: path))
        } catch {
            throw UnreadableSource(path: path, wanted: wanted, reason: error.localizedDescription)
        }
        guard let text = String(bytes: bytes, encoding: .utf8) else {
            throw UnreadableSource(notUTF8: path, wanted: wanted)
        }
        return SpySource(path: path, text: text)
    }
}

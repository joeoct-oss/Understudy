//
//  ListFile.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A file listing paths, one a line, that a command reads in place of a long command line.
enum ListFile {
    /// Writes `paths` to `file`, only when they changed, so the command that reads it reruns only
    /// when a file is added or removed, and gives `file`.
    static func write(_ paths: [URL], to file: URL) throws -> URL {
        let text = paths.map { path in path.filePath + "\n" }.joined()
        if (try? String(contentsOf: file, encoding: .utf8)) != text {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        return file
    }
}

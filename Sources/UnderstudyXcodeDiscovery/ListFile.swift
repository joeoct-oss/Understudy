//
//  ListFile.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A file listing paths, one a line, that a command reads in place of a long command line.
public enum ListFile {
    /// Writes `paths` to `file`, only when they changed, so the command that reads it reruns only
    /// when a file is added or removed, and gives `file`. A path with a line break would read as
    /// two paths, so it stops the build instead.
    public static func write(_ paths: [URL], to file: URL) throws -> URL {
        let filePaths = paths.map(\.filePath)
        if let broken = filePaths.first(where: { filePath in filePath.contains(where: \.isNewline) }) {
            throw SpiesPluginError.lineBreakInPath(broken)
        }
        // Compared as bytes: two spellings of a name Unicode counts as equal are different files
        // on a filesystem that compares bytes, so the list must be written again.
        let bytes = Data(filePaths.map { filePath in filePath + "\n" }.joined().utf8)
        if (try? Data(contentsOf: file)) != bytes {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try bytes.write(to: file, options: .atomic)
        }
        return file
    }
}

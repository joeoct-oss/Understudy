//
//  OutputFile.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A file a command writes for the build. It is written only when its content changes, since a new
/// date would make the build compile the test target again, and Xcode 16.4 and later run every
/// command on every build.
enum OutputFile {
    /// Writes `data` to the file at `path` unless the file already holds it. Only a missing file
    /// counts as changed: one that can't be read throws, so it is never overwritten unread.
    static func write(_ data: Data, to path: String) throws {
        let file = URL(fileURLWithPath: path)
        if FileManager.default.fileExists(atPath: path) {
            guard try Data(contentsOf: file) != data else {
                return
            }
        }
        try data.write(to: file, options: .atomic)
    }
}

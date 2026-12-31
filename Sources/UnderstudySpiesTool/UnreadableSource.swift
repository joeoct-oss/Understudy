//
//  UnreadableSource.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySpyWriting

/// A source file the tool can't read, reported at the file's first line, so the build shows which
/// one it is. The compiler may never see the file: a folder named in the plugin's list file is
/// read whole.
///
/// - `Error`: thrown to stop the command.
struct UnreadableSource: Error {
    /// What the build log shows.
    let problem: SpyProblem

    /// The file at `path` can't be read to look for `wanted`, for the system's `reason`.
    init(path: String, wanted: String, reason: String) {
        self.init(
            path: path,
            message: "understudy-spies can't read this file, so it can't look for \(wanted). \(reason)"
        )
    }

    /// The file at `path`, read to look for `wanted`, isn't UTF-8.
    init(notUTF8 path: String, wanted: String) {
        self.init(
            path: path,
            message: "understudy-spies can't read this file as UTF-8, so it can't look for \(wanted). "
                + "Save the file as UTF-8."
        )
    }

    /// An error with `message` at the first line of the file at `path`.
    private init(path: String, message: String) {
        problem = SpyProblem(.error, at: SourcePlace(path: path, line: 1, column: 1), message)
    }
}

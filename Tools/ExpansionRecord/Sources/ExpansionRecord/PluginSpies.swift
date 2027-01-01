//
//  PluginSpies.swift
//  ExpansionRecord
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySpyWriting

/// What the spy plugin writes for one file of a module, as `understudy-spies write` does.
struct PluginSpies {
    /// The protocols the file marks.
    let marked: Int
    /// The spies' code.
    let code: String
    /// Whether the plugin reports an error in the file.
    let isRefused: Bool

    /// The spies for the protocols `source` marks; `nil` when it marks none.
    ///
    /// `scripts/compare-expansions.sh` puts a type that refuses every file in this one's place for
    /// a commit from before the plugin.
    init?(source: String) {
        guard source.utf8.firstRange(of: "understudy:spy".utf8) != nil else {
            return nil
        }
        let file = SpySource(path: "source.swift", text: source)
        let spies = SpyScanner.spies(of: "RecordedModule", in: [file])
        guard !spies.list.marked.isEmpty else {
            return nil
        }
        marked = spies.list.marked.count
        code = spies.publicSpies + spies.internalSpies
        isRefused = spies.problems.contains { problem in problem.severity == .error }
    }
}

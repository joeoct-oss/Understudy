//
//  CallWatchers.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// What runs on each call to a spy, with the call's input: for ``CallOrder`` and for tasks waiting
/// on a call.
struct CallWatchers<Input> {
    /// Each watcher, by its key. `var` because watchers come and go.
    private var watchers: [Int: (Input) -> Void]

    /// The key the next watcher gets, so adding one never replaces another. `var` because each
    /// watcher takes one.
    private var nextKey: Int

    /// Whether there are none, as on most calls.
    var isEmpty: Bool {
        watchers.isEmpty
    }

    /// Creates a list with no watchers.
    init() {
        watchers = [:]
        nextKey = 0
    }

    /// Adds the watcher `make` gives for its key, and gives the key. `mutating` because
    /// a new value would copy every watcher.
    mutating func add(_ make: (Int) -> (Input) -> Void) -> Int {
        let key = nextKey
        nextKey += 1
        watchers[key] = make(key)
        return key
    }

    /// Takes the watcher with `key` off, and says whether it was there. `mutating`
    /// because a new value would copy every watcher.
    mutating func remove(_ key: Int) -> Bool {
        watchers.removeValue(forKey: key) != nil
    }

    /// The watchers to run for one call, copied so they run outside the spy's lock; no copy when
    /// there are none.
    func forOneCall() -> [(Input) -> Void] {
        watchers.isEmpty ? [] : Array(watchers.values)
    }
}

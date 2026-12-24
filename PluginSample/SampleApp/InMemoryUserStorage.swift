//
//  InMemoryUserStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Account
import Domain

/// Keeps users while the app runs. The sample has no server, so a sync fetches nothing.
///
/// A `SyncedUserStorage`, so `SignIn` can use it.
actor InMemoryUserStorage: SyncedUserStorage {
    // `var` because each save adds a user.
    private var users: [String: User]

    init() {
        users = [:]
    }

    func user(named name: String) -> User? {
        users[name]
    }

    func save(_ user: User) {
        users[user.name] = user
    }

    func sync() { }
}

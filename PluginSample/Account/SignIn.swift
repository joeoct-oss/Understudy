//
//  SignIn.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain

/// Signs users in, and signs up the ones the storage doesn't know.
///
/// `Sendable` so a sign-in can run in any task.
public struct SignIn: Sendable {
    /// Where users are found and kept.
    private let storage: any SyncedUserStorage

    /// A sign-in that finds and keeps its users in `storage`.
    public init(storage: any SyncedUserStorage) {
        self.storage = storage
    }

    /// Signs in the user named `name` and returns the greeting to show.
    public func greeting(for name: String) async throws -> String {
        try await storage.sync()
        if let user = try await storage.user(named: name) {
            return "Welcome back, \(user.name)"
        }
        let newUser = User(name: name)
        try await storage.save(newUser)
        return "Welcome, \(name)"
    }
}

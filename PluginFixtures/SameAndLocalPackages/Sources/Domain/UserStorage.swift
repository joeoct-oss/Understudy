//
//  UserStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A user the app knows.
public struct User: Equatable, Sendable {
    /// The user's name.
    public let name: String

    /// A user named `name`.
    public init(name: String) {
        self.name = name
    }
}

// understudy:spy
/// Where users are kept.
public protocol UserStorage: Sendable {
    /// The user named `name`, if one is kept.
    func user(named name: String) async throws -> User?
    /// Keeps `user`.
    func save(_ user: User) async throws
}

/// Greets the users a storage knows.
public struct Greeter: Sendable {
    let storage: any UserStorage

    /// A greeter that finds users in `storage`.
    public init(storage: any UserStorage) {
        self.storage = storage
    }

    /// The greeting for the user named `name`.
    public func greeting(for name: String) async throws -> String {
        guard let user = try await storage.user(named: name) else {
            return "Who are you?"
        }
        return "Hello, \(user.name)"
    }
}

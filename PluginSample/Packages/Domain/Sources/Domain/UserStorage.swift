//
//  UserStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Where users are kept.
public protocol UserStorage: Sendable {
    /// The user named `name`, if one is kept.
    func user(named name: String) async throws -> User?
    /// Keeps `user`.
    func save(_ user: User) async throws
}

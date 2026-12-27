//
//  TokenStore.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Where the sign-in token is kept.
public protocol TokenStore: Sendable {
    /// The kept token.
    func token() async throws -> String
    /// Keeps `token`.
    func save(_ token: String) async throws
}

// understudy:spy
/// A message shown on screen.
@MainActor
public protocol Banner {
    /// Shows `message`.
    func show(_ message: String)
}

// understudy:spy
/// Which features are on.
public protocol FeatureFlags {
    /// Whether `flag` is on.
    static func isOn(_ flag: String) -> Bool
}

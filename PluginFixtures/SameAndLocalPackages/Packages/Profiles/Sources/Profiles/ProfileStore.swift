//
//  ProfileStore.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

@_exported import ProfileNames

// understudy:spy
/// Where profiles are kept.
public protocol ProfileStore: Sendable {
    /// The name shown for the user `userID`.
    func displayName(for userID: Int) async throws -> String
    /// Changes the name shown for the user `userID`.
    func rename(_ userID: Int, to name: ProfileName) async throws
}

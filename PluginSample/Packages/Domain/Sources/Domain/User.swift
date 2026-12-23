//
//  User.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A user the app knows.
///
/// `Equatable` so a test can compare the user a storage was asked to save; `Sendable` so a user
/// can cross into a storage that is an actor.
public struct User: Equatable, Sendable {
    /// The user's name.
    public let name: String

    /// A user named `name`.
    public init(name: String) {
        self.name = name
    }
}

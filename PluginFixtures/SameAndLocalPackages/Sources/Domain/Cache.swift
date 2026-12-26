//
//  Cache.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Profiles

// understudy:spy
/// Entries kept by key.
public protocol Cache {
    /// What the cache keeps.
    associatedtype Entry

    /// The entry kept for `key`, if any.
    func entry(forKey key: String) -> Entry?
    /// Keeps `entry` for `key`.
    func store(_ entry: Entry, forKey key: String)
}

/// A record an archive keeps.
open class Record {
    /// Makes an empty record.
    public init() { }
}

// understudy:spy
/// Records kept for good, each function generic over a class.
public protocol Archive {
    /// Keeps `record`, and gives back the one it takes the place of, if any.
    func put<Item: Record>(_ record: Item, replacing earlier: Item?) -> Item?
}

// A parent and its child, both in this module.

// understudy:spy
/// Something that can be emptied.
public protocol Clearable {
    /// Empties it.
    func clear()
}

// understudy:spy
/// The sessions kept for signed-in users.
public protocol SessionCache: Clearable {
    /// How many sessions are kept.
    var sessionCount: Int { get }
}

// A child here whose parent is in the local package.

// understudy:spy
/// Accounts, on top of their profiles.
public protocol AccountStore: ProfileStore {
    /// Deletes the account of the user `userID`.
    func deleteAccount(for userID: Int) async throws
}

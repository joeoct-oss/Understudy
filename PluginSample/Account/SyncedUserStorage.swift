//
//  SyncedUserStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain

// Its parent is marked in the Domain package, so the spy the plugin writes for this one forwards
// the parent's functions to the parent's spy.

// understudy:spy
/// A storage that also fetches the users kept on a server.
public protocol SyncedUserStorage: UserStorage {
    /// Fetches the server's users into the storage.
    func sync() async throws
}

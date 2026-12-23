//
//  BookshopError.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Why the shop's server gave no books.
///
/// Conformances:
/// - `Error`, so the client throws it.
/// - `Equatable`, so a caller can tell one status from another.
public enum BookshopError: Error, Equatable {
    /// The server is busy, even after the last try.
    case busy
    /// A status the app doesn't know.
    case unexpectedStatus(Int)
}

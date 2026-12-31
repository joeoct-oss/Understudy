//
//  Shelf.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Books on a shelf, in a module no build changes.
public protocol Shelf: Sendable {
    /// How many books are on the shelf.
    func bookCount() -> Int
}

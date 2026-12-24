//
//  Shelf.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Remembers what the reader bought.
public protocol Shelf {
    /// Puts the books on the reader's shelf.
    func add(_ books: [Book], receipt: String)
}

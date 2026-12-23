//
//  Store.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Keeps the stock count of each item.
public protocol Store: Sendable {
    /// The number of `item` in stock.
    func count(of item: String) -> Int
}

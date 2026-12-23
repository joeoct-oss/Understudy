//
//  Analytics.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Counts what happens in the shop.
public protocol Analytics {
    /// Records one event.
    func track(_ event: String)
}

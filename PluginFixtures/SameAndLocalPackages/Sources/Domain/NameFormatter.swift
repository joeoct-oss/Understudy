//
//  NameFormatter.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Rewrites names in place.
public protocol NameFormatter {
    /// Rewrites `name` as it is shown.
    func format(_ name: inout String)
    /// Replaces `value` with the one kept for `key`.
    func restore<Value>(_ value: inout Value, forKey key: String)
    /// Notes `reason` when notes are kept.
    func note(_ reason: @autoclosure () -> String)
}

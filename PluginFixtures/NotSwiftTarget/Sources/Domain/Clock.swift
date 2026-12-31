//
//  Clock.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// The time of day.
public protocol Clock: Sendable {
    /// The seconds since midnight.
    func secondsSinceMidnight() -> Int
}

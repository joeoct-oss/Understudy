//
//  Inbox.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Messages waiting to be read.
public protocol Inbox: Sendable {
    /// How many messages are unread.
    func unreadCount() -> Int
}

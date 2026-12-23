//
//  screen-that-waits-01-order-board.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Where the screen asks how far an order is.
///
/// Requirements:
/// - `Sendable`, because the screen waits for
///   its answers without blocking the app.
public protocol OrderBoard: Sendable {
    /// What the kitchen says about the order.
    func status(ofOrder number: Int) async throws -> String
}

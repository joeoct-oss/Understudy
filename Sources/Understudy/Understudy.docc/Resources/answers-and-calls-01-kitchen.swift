//
//  answers-and-calls-01-kitchen.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Why the kitchen can't make a dish.
///
/// Conformances:
/// - `Error`, so the kitchen throws it.
public enum KitchenError: Error {
    /// None of the dish is left.
    case soldOut
}

/// Where the waiter sends the orders.
public protocol Kitchen {
    /// Starts a dish, and returns the
    /// minutes until it is ready.
    func cook(_ dish: String) throws -> Int
}

/// What a table owes.
public protocol Bill {
    /// Writes a dish on the table's bill.
    func add(dish: String, table: Int)
}

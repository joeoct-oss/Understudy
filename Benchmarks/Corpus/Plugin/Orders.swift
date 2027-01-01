//
//  Orders.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// What an app's module holds when the spy plugin writes its spies: no import of Understudy, and
// protocols other modules see beside one they don't.

// understudy:spy
/// What each store of the module does.
public protocol Store {
    /// What the store holds.
    associatedtype Item

    /// The name over the store's door.
    var name: String { get }

    /// The item at `position`.
    func item(at position: Int) async throws -> Item
}

// understudy:spy
/// A store whose spy forwards what it inherits to its parent's.
public protocol OrderStore: Store where Item == String {
    /// Whether the store takes orders.
    var isOpen: Bool { get set }

    /// Places `order`, and returns its number.
    func place(_ order: String, isUrgent: Bool) throws -> Int
    /// Cancels the orders with `numbers`.
    func cancel(_ numbers: [Int]) async
}

// understudy:spy
/// A protocol only the module and its tests see.
protocol OrderLog {
    static func make() -> Int

    func write(_ line: String)

    subscript(line: Int) -> String { get }
}

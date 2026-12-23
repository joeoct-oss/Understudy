//
//  answers-and-calls-02-waiter.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Takes the orders of the tables.
public struct Waiter {
    private let kitchen: any Kitchen
    private let bill: any Bill

    /// Makes a waiter who sends orders to
    /// `kitchen` and writes them on `bill`.
    public init(kitchen: any Kitchen, bill: any Bill) {
        self.kitchen = kitchen
        self.bill = bill
    }

    /// Orders one dish, and returns
    /// what to tell the table.
    public func order(_ dish: String, table: Int) -> String {
        do {
            let minutes = try kitchen.cook(dish)
            bill.add(dish: dish, table: table)
            return "\(dish) in \(minutes) minutes"
        } catch {
            return "No \(dish) today"
        }
    }
}

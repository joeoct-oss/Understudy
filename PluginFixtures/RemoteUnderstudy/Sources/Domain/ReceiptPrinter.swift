//
//  ReceiptPrinter.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Prints receipts.
public protocol ReceiptPrinter: Sendable {
    /// Prints a receipt for `total`, and gives its number.
    func printReceipt(for total: Int) throws -> Int
}

//
//  Ledger.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// The module of the target `Domain-Core` is `Domain_Core`: its spy file must import that name.

// understudy:spy
/// The entries of an account's ledger.
public protocol Ledger {
    /// The balance, in cents.
    func balance() -> Int
}

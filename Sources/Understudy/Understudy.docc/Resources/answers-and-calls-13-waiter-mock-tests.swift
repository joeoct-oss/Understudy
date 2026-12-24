//
//  answers-and-calls-13-waiter-mock-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Testing
import Understudy

@Suite("What the waiter must do", .verifiesMocks)
struct WaiterMockTests {
    let kitchen: SpyKitchen
    let bill: SpyBill
    let waiter: Waiter

    init() {
        kitchen = SpyKitchen()
        bill = SpyBill()
        waiter = Waiter(kitchen: kitchen, bill: bill)
    }

    @Test("A dish is billed once, to its table")
    func billsOnce() {
        bill.addSpy.expect { entry in
            entry.dish == "Soup" && entry.table == 4
        }

        _ = waiter.order("Soup", table: 4)
    }
}

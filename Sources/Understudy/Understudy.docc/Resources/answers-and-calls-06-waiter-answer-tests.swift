//
//  answers-and-calls-06-waiter-answer-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Testing
import Understudy

@Suite("What the waiter tells the table")
struct WaiterAnswerTests {
    let kitchen: SpyKitchen
    let waiter: Waiter

    init() {
        kitchen = SpyKitchen()
        waiter = Waiter(
            kitchen: kitchen,
            bill: SpyBill()
        )
    }

    @Test("The table hears how long its dish takes")
    func tellsTheWait() {
        kitchen.cookSpy.willReturn(15)

        let reply = waiter.order("Soup", table: 4)

        #expect(reply == "Soup in 15 minutes")
    }
}

//
//  answers-and-calls-13-waiter-call-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Testing
import Understudy

@Suite("What the waiter asks for")
struct WaiterCallTests {
    let kitchen = SpyKitchen()
    let bill = SpyBill()
    let waiter: Waiter

    init() {
        waiter = Waiter(kitchen: kitchen, bill: bill)
    }

    @Test("Every dish reaches the kitchen, in order")
    func sendsEveryDish() {
        _ = waiter.order("Soup", table: 4)
        _ = waiter.order("Fish", table: 4)

        let expectedDishes = ["Soup", "Fish"]
        #expect(kitchen.cookSpy.calls == expectedDishes)
    }

    @Test("The dish goes on the bill of its table")
    func billsTheTable() {
        _ = waiter.order("Soup", table: 4)

        let entry = bill.addSpy.lastCall
        #expect(entry?.dish == "Soup")
        #expect(entry?.table == 4)
    }

    @Test("A dish that is sold out costs nothing")
    func billsNothingForASoldOutDish() {
        kitchen.cookSpy.willThrow(KitchenError.soldOut)

        _ = waiter.order("Fish", table: 4)

        #expect(!bill.addSpy.wasCalled)
    }

    @Test("The kitchen accepts a dish before it is billed")
    func cooksBeforeItBills() {
        let order = CallOrder {
            Watched(kitchen.cookSpy, as: "cook")
            Watched(bill.addSpy, as: "bill")
        }

        _ = waiter.order("Soup", table: 4)

        let expectedOrder = ["cook", "bill"]
        #expect(order.names == expectedOrder)
    }
}

//
//  answers-and-calls-12-waiter-call-tests.swift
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
    let kitchen: SpyKitchen
    let bill: SpyBill
    let waiter: Waiter

    init() {
        kitchen = SpyKitchen()
        bill = SpyBill()
        waiter = Waiter(kitchen: kitchen, bill: bill)
    }

    @Test("Every dish the table orders is cooked once")
    func cooksEveryDish() {
        _ = waiter.order("Soup", table: 4)
        _ = waiter.order("Fish", table: 4)

        let cookedDishes = kitchen.cookSpy.calls.sorted()
        let expectedDishes = ["Fish", "Soup"]
        #expect(cookedDishes == expectedDishes)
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
}

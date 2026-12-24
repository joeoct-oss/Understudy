//
//  answers-and-calls-09-waiter-answer-tests.swift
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

    @Test("Only the dish that is sold out is refused")
    func refusesTheSoldOutDish() {
        kitchen.cookSpy.willReturn(15)
        kitchen.cookSpy.willThrow(
            KitchenError.soldOut,
            for: "Fish"
        )

        let fishReply = waiter.order("Fish", table: 4)
        let soupReply = waiter.order("Soup", table: 4)

        #expect(fishReply == "No Fish today")
        #expect(soupReply == "Soup in 15 minutes")
    }

    @Test("A dish refused once can be ordered again")
    func ordersAgainAfterARefusal() {
        kitchen.cookSpy.willGiveNext(
            .failure(KitchenError.soldOut),
            then: .success(20)
        )

        let firstReply = waiter.order("Soup", table: 4)
        let secondReply = waiter.order("Soup", table: 4)

        #expect(firstReply == "No Soup today")
        #expect(secondReply == "Soup in 20 minutes")
    }

    @Test("Each dish has a wait of its own")
    func tellsEachDishsWait() {
        let minutesByDish = ["Soup": 10, "Stew": 40]
        kitchen.cookSpy.willAnswer { dish in
            guard let minutes = minutesByDish[dish] else {
                throw KitchenError.soldOut
            }
            return minutes
        }

        let stewReply = waiter.order("Stew", table: 4)
        let fishReply = waiter.order("Fish", table: 4)

        #expect(stewReply == "Stew in 40 minutes")
        #expect(fishReply == "No Fish today")
    }
}

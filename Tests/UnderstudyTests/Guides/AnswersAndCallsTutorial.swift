//
//  AnswersAndCallsTutorial.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if compiler(>=6.1)
    import Testing
    import Understudy

    // The tutorial's files, in the order a reader writes them: the app's file
    // first, then its tests'.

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

    /// The kitchen the tests give the waiter.
    ///
    /// Conformances:
    /// - `Kitchen`, so a test passes it
    ///   in place of the real kitchen.
    @GenerateSpies
    final class SpyKitchen: Kitchen {
        @Spied func cook(_ dish: String) throws -> Int
    }

    /// The bill the tests give the waiter.
    ///
    /// Conformances:
    /// - `Bill`, so a test passes it
    ///   in place of the real bill.
    @GenerateSpies
    final class SpyBill: Bill {
        @Spied func add(dish: String, table: Int)
    }

    @Suite("What the waiter tells the table")
    struct WaiterAnswerTests {
        let kitchen = SpyKitchen()
        let waiter: Waiter

        init() {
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

    @Suite("What the waiter must do", .verifiesMocks)
    struct WaiterMockTests {
        let kitchen = SpyKitchen()
        let bill = SpyBill()
        let waiter: Waiter

        init() {
            waiter = Waiter(kitchen: kitchen, bill: bill)
        }

        @Test("A dish is billed once, to its table")
        func billsOnce() {
            bill.addSpy.expect { entry in
                entry.dish == "Soup" && entry.table == 4
            }

            _ = waiter.order("Soup", table: 4)
        }

        @Test("A dish that is sold out is never billed")
        func neverBillsASoldOutDish() {
            kitchen.cookSpy.willThrow(KitchenError.soldOut)
            bill.addSpy.expectNoCalls()

            _ = waiter.order("Fish", table: 4)
        }
    }
#endif

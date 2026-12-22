//
//  CheckoutTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Testing
import Understudy

/// The checkout's promises: it charges the whole basket, keeps the books once they are paid for,
/// and leaves everything as it was when the payment fails.
@MainActor
@Suite("Checkout")
struct CheckoutTests {
    let till = SpyTill()
    let shelf = SpyShelf()
    let analytics = SpyAnalytics()
    let books = [
        Book.sample(title: "Emma", priceInCents: 905),
        Book.sample(title: "The Cairo Trilogy", priceInCents: 1_850),
    ]
    let checkout: Checkout

    init() {
        checkout = Checkout(
            basket: books,
            till: till,
            shelf: shelf,
            analytics: analytics
        )
    }

    @Test("Paying puts the books on the shelf with their receipt")
    func putsTheBooksOnTheShelf() async throws {
        till.chargeSpy.willReturn("R-1")

        try await checkout.pay()

        let expectedCharges = [2_755]
        #expect(till.chargeSpy.calls == expectedCharges)
        let kept = try #require(shelf.addSpy.lastCall)
        #expect(kept.books == books)
        #expect(kept.receipt == "R-1")
        #expect(checkout.basket.isEmpty)
    }

    @Test("A declined payment leaves the basket as it was", .verifiesMocks)
    func keepsTheBasketWhenDeclined() async {
        till.chargeSpy.willThrow(PaymentError.declined)
        shelf.addSpy.expectNoCalls()
        analytics.trackSpy.expectNoCalls()

        await #expect(throws: PaymentError.declined) {
            try await checkout.pay()
        }

        #expect(checkout.basket == books)
    }

    @Test("Tapping pay twice charges once", .timeLimit(.minutes(1)))
    func chargesOnceForTwoTaps() async throws {
        let payment = till.chargeSpy.holdNextCall()
        async let firstTap: Void = checkout.pay()
        await payment.arrived(within: 10)

        try await checkout.pay()
        payment.resume(returning: "R-1")
        try await firstTap

        #expect(till.chargeSpy.callCount == 1)
        #expect(shelf.addSpy.callCount == 1)
    }

    @Test("Nothing reaches the shelf before it is paid for")
    func chargesBeforeItKeeps() async throws {
        let order = CallOrder {
            Watched(till.chargeSpy, as: "charge")
            Watched(shelf.addSpy, as: "shelf")
            Watched(analytics.trackSpy, as: "analytics")
        }

        try await checkout.pay()

        let expectedOrder = ["charge", "shelf", "analytics"]
        #expect(order.names == expectedOrder)
    }
}

//
//  Checkout.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The basket, and the way out of the shop.
@MainActor
public final class Checkout {
    // `var` because paying empties it.
    /// The books in the basket.
    public private(set) var basket: [Book]

    private let till: any Till
    private let shelf: any Shelf
    private let analytics: any Analytics
    // `var` because a payment sets it for as long as it runs.
    private var isPaying: Bool

    /// Starts a checkout with these books.
    public init(
        basket: [Book],
        till: any Till,
        shelf: any Shelf,
        analytics: any Analytics
    ) {
        isPaying = false
        self.basket = basket
        self.till = till
        self.shelf = shelf
        self.analytics = analytics
    }

    /// Pays for the basket. A declined payment leaves everything as it was. With an
    /// empty basket, or during a payment, it does nothing.
    public func pay() async throws(PaymentError) {
        guard !isPaying, !basket.isEmpty else {
            return
        }
        isPaying = true
        defer {
            isPaying = false
        }
        let total = basket.reduce(0) { sum, book in sum + book.priceInCents }
        let receipt = try await till.charge(cents: total)
        shelf.add(basket, receipt: receipt)
        analytics.track("bought")
        basket = []
    }
}

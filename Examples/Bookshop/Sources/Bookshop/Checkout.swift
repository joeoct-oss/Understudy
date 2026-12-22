//
//  Checkout.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Why a payment failed.
///
/// Conformances:
/// - `Error`, so the till throws it.
public enum PaymentError: Error {
    /// The bank said no.
    case declined
}

/// Takes the money.
///
/// Requirements:
/// - `Sendable`, because paying doesn't block the app.
public protocol Till: Sendable {
    /// Charges the reader, and returns the receipt's number.
    func charge(cents: Int) async throws(PaymentError) -> String
}

/// Remembers what the reader bought.
public protocol Shelf {
    /// Puts the books on the reader's shelf.
    func add(_ books: [Book], receipt: String)
}

/// Counts what happens in the shop.
public protocol Analytics {
    /// Records one event.
    func track(_ event: String)
}

/// The basket, and the way out of the shop.
@MainActor
public final class Checkout {
    // `var` because paying empties it.
    /// The books in the basket.
    public private(set) var basket: [Book]

    private let till: any Till
    private let shelf: any Shelf
    private let analytics: any Analytics

    /// Starts a checkout with these books.
    public init(
        basket: [Book],
        till: any Till,
        shelf: any Shelf,
        analytics: any Analytics
    ) {
        self.basket = basket
        self.till = till
        self.shelf = shelf
        self.analytics = analytics
    }

    /// Pays for the basket. A declined payment leaves everything as it was.
    public func pay() async throws(PaymentError) {
        let total = basket.reduce(0) { sum, book in sum + book.priceInCents }
        let receipt = try await till.charge(cents: total)
        shelf.add(basket, receipt: receipt)
        analytics.track("bought")
        basket = []
    }
}

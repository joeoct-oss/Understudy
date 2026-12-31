//
//  LandingPageGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySamples

/// The examples of the `UnderstudySamples` landing page, as the page shows them. Their types sit in
/// the suite, since other tests of this target have a `Product` and an `Order` of their own.
@Suite("Guide: complete sample values")
struct LandingPageGuide {
    /// What the page's shop sells.
    @Sample
    struct Product {
        let id: UUID
        let name: String
        let price: Decimal
        @SampleDefault("EGP") let currency: String
    }

    /// A cart with two ways to make it.
    @Sample
    final class Cart {
        let owner: String
        let limit: Int

        @SampleInit
        init(owner: String, limit: Int = 10) {
            self.owner = owner
            self.limit = limit
        }

        convenience init(guest number: Int) {
            self.init(owner: "Guest \(number)", limit: 1)
        }
    }

    /// How far an order's payment is, and the order that holds it.
    ///
    /// Conformances:
    /// - `Equatable`, so a test compares it.
    @Sample
    enum PaymentState: Equatable {
        case pending(since: Date)
        @SampleCase
        case paid(receiptNumber: String, amount: Decimal)
    }

    @Sample
    struct Order {
        let id: UUID
        let payment: PaymentState
    }

    @Test("A test names only the value it is about")
    func namesOnlyThePrice() {
        let freeProduct = Product.sample(price: 0)
        let products = Product.samples(3)

        #expect(freeProduct.currency == "EGP")
        #expect(products.last?.name == "Product 3")
    }

    @Test("The marked init builds the sample")
    func callsTheMarkedInit() {
        let cart = Cart.sample(owner: "Ana")

        #expect(cart.limit == 10)
    }

    @Test("The marked case is the sample")
    func returnsTheMarkedCase() {
        let order = Order.sample()

        let paid = PaymentState.paid(receiptNumber: "", amount: 0)
        #expect(order.payment == paid)
    }
}

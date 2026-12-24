//
//  ScriptAnswersByArgumentGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Script answers by argument" guide, as the guide shows them.
@Suite("Guide: script answers by argument")
struct ScriptAnswersByArgumentGuide {
    private let catalog: CatalogSpy
    private let auth: AuthSpy
    private let orders: OrdersSpy

    init() {
        catalog = CatalogSpy()
        auth = AuthSpy()
        orders = OrdersSpy(place: .pending)
    }

    @Test("A catalog answers each product id as scripted")
    func catalogAnswersByProductID() {
        catalog.productSpy.willReturn(.lamp, for: 1)
        catalog.productSpy.willReturn(
            .chair,
            when: { productID in productID > 100 }
        )

        #expect(catalog.product(id: 1) == .lamp)
        #expect(catalog.product(id: 101) == .chair)
        #expect(catalog.product(id: 2) == nil)
    }

    @Test("Signing in throws for a blocked user and returns for a guest")
    func signInThrowsByArgument() throws {
        auth.signInSpy.willThrow(
            AuthError.locked,
            for: "blocked"
        )
        auth.signInSpy.willReturn(
            "guest",
            when: { userName in userName.isEmpty }
        )

        #expect(throws: AuthError.locked) {
            try auth.signIn(userName: "blocked")
        }
        #expect(try auth.signIn(userName: "") == "guest")
    }

    @Test("An order with several parameters is answered by a condition")
    func severalParametersUseACondition() {
        orders.placeSpy.willReturn(
            .paid,
            when: { order in
                order.productID == 7 && order.express
            }
        )

        let express = orders.place(productID: 7, express: true)
        #expect(express == .paid)
        let standard = orders.place(productID: 7, express: false)
        #expect(standard == .pending)
    }

    @Test("A default scripted first leaves room for the exceptions after it")
    func defaultFirstThenExceptions() {
        catalog.productSpy.willReturn(.chair)
        catalog.productSpy.willReturn(.lamp, for: 1)

        #expect(catalog.product(id: 1) == .lamp)
        #expect(catalog.product(id: 2) == .chair)
    }
}

/// A product the catalog sells.
///
/// Conformances:
/// - `Equatable`, so a test can compare the product a call gave.
/// - `Sendable`, so a spy that answers it can be kept by the suite.
private enum Product: Equatable, Sendable {
    case lamp
    case chair
}

/// Finds products by their id.
@GenerateSpies
private protocol Catalog {
    func product(id: Int) -> Product?
}

/// Why signing in fails.
///
/// Conformances:
/// - `Error`, so the sign-in spy can throw it and a test can expect it.
private enum AuthError: Error {
    /// The account is blocked.
    case locked
}

/// Signs a user in and gives the account's name.
@GenerateSpies
private protocol Auth {
    func signIn(userName: String) throws -> String
}

/// Where an order stands once it is placed.
///
/// Conformances:
/// - `Equatable`, so a test can compare the state a call gave.
/// - `Sendable`, so a spy that answers it can be kept by the suite.
private enum OrderState: Equatable, Sendable {
    case pending
    case paid
}

/// Places orders.
@GenerateSpies
private protocol Orders {
    func place(productID: Int, express: Bool) -> OrderState
}

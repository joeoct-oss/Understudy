//
//  CheckoutTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import TestSupport
import Testing
import Understudy

@Suite struct CheckoutTests {
    @Test("A second test target uses the same shared spy")
    func usesTheSharedSpy() async throws {
        let gateway = approvingGateway(receipt: "Checkout-1")

        let receipt = try await Checkout(gateway: gateway).pay(cents: 250)

        #expect(receipt == "Checkout-1")
        #expect(gateway.chargeSpy.callCount == 1)
    }
}

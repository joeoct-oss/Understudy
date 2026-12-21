//
//  ReceiptTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import TestSupport
import Testing
import Understudy

@Suite struct ReceiptTests {
    @Test func usesTheSharedSpy() async throws {
        let gateway = approvingGateway(receipt: "Receipt-1")

        let receipt = try await Checkout(gateway: gateway).pay(cents: 250)

        #expect(receipt == "Receipt-1")
        #expect(gateway.chargeSpy.callCount == 1)
    }
}

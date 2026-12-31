//
//  CheckThatAMockWasUsedXCTestGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy
import XCTest

/// Where the app takes the money.
@GenerateSpies
private protocol Payments {
    func charge(_ amount: Int)
}

/// An order that is paid once.
private struct Order {
    let payments: any Payments

    func pay() {
        payments.charge(20)
    }
}

/// The XCTest example of the "Check that a mock was used" guide, as the guide shows it. It is an
/// XCTest test, since that is what the example is about.
final class CheckoutTests: XCTestCase {
    func testPaysOnce() {
        let payments = PaymentsSpy()
        payments.chargeSpy.expect(times: 1)

        Order(payments: payments).pay()

        XCTAssertEqual(payments.chargeSpy.verify(), [])
    }
}

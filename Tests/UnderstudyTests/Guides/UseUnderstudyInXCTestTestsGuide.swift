//
//  UseUnderstudyInXCTestTestsGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP
import XCTest

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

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

/// What tells which version of the app is running.
@GenerateSpies
private protocol AppVersion {
    static func current() -> Int
}

/// A weather station the app asks for its forecast.
private struct Station {
    let session: URLSession

    /// The status the station answers with.
    func status() async throws -> Int? {
        let address = try XCTUnwrap(URL(string: "https://example.com/forecast"))
        let (_, response) = try await session.data(from: address)
        return (response as? HTTPURLResponse)?.statusCode
    }
}

/// The first example of the "Use Understudy in XCTest tests" guide, as the guide shows it. The
/// guide's examples are XCTest tests, since that is what they are about.
final class CheckoutTests: XCTestCase {
    func testPaysOnce() {
        let payments = PaymentsSpy()
        payments.chargeSpy.expect(times: 1)
        addTeardownBlock { [chargeSpy = payments.chargeSpy] in chargeSpy.verify() }

        Order(payments: payments).pay()
    }
}

/// The guide's other examples.
final class UseUnderstudyInXCTestTestsGuide: XCTestCase {
    func testReadsTheVersion() async throws {
        try await AppVersionSpy.withFreshSpies {
            AppVersionSpy.currentSpy.willReturn(8)

            XCTAssertEqual(AppVersionSpy.current(), 8)
        }
    }

    func testShowsTheForecast() async throws {
        let server = StubServer()
        addTeardownBlock { server.verify() }
        server.route(.get, "/forecast")
            .willReturn(StubResponse(status: 200))

        let status = try await Station(session: server.session()).status()

        XCTAssertEqual(status, 200)
    }
}

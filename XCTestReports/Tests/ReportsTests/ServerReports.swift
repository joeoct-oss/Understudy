//
//  ServerReports.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyHTTP
import XCTest

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Problems of a stub server, each found in an XCTest test.
final class ServerReports: XCTestCase {
    /// A server that outlives its test, so it goes away too late to report by itself.
    private static let keptServer = StubServer()

    func testServerProblem() async throws {
        // reports: matched no route
        let server = StubServer()
        try await request("/forecast", from: server)
        server.verify()
    }

    func testForgottenServer() async throws {
        // reports: matched no route
        let server = StubServer()
        try await request("/forecast", from: server)
    }

    func testKeptServerVerifiedInATeardownBlock() async throws {
        addTeardownBlock {
            Self.keptServer.verify()
        }
        // reports: has no answer for
        _ = Self.keptServer.route(.get, "/forecast")
        try await request("/forecast", from: Self.keptServer)
    }

    func testTwoProblemsWhenTheTestStopsAtAFailure() async throws {
        continueAfterFailure = false
        // reports: matched no route
        let server = StubServer()
        // reports: has no answer for
        _ = server.route(.get, "/forecast")
        try await request("/forecast", from: server)
        try await request("/alerts", from: server)
        server.verify()
    }

    func testNoProblem() async throws {
        let server = StubServer()
        server.route(.get, "/forecast").willReturn(StubResponse(status: 200))
        try await request("/forecast", from: server)
        server.verify()
    }

    /// Sends a request for `path` to `server`. Its own error is left out: the report is the test's.
    private func request(_ path: String, from server: StubServer) async throws {
        let address = try XCTUnwrap(URL(string: "https://example.com\(path)"))
        _ = try? await server.session().data(from: address)
    }
}

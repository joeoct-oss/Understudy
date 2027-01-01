//
//  ServerClockBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Foundation
import Testing
import Understudy
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// What answers driven by a `TestClock`, redirects and checks of a long record cost. No bare
/// protocol class does the same work, so these have no floor.
@Suite("The stub server's clock, redirects and record", .serialized)
struct ServerClockBenchmarks {
    /// The requests each run sends.
    private static let requests = 10

    /// The requests a route holds before it is checked.
    private static let recorded = 1_000

    private let clock: TestClock
    private let server: StubServer
    private let session: URLSession
    private let address: URL

    init() throws {
        clock = TestClock()
        server = StubServer(clock: clock)
        session = server.session()
        address = try #require(URL(string: "https://api.example.com/start"))
    }

    /// Times an answer that waits 5 seconds of the test's clock.
    @Test("A delayed answer")
    func delayedAnswer() async throws {
        let route = server.route(.get, "/start")
        route.willReturn(.status(204).delayed(by: .seconds(5)))
        try await time("An answer delayed on a `TestClock`", on: route) {
            async let answered = session.data(from: address)
            try #require(await clock.waitForSleep(endingWithin: .seconds(5), within: 10))
            await clock.advance(by: .seconds(5))
            _ = try await answered
        }
    }

    /// Times a request that times out on the test's clock.
    @Test("A timeout")
    func timeout() async throws {
        let route = server.route(.get, "/start")
        route.willReturn(.status(204).delayed(by: .seconds(50)))
        // `var` because it gains a timeout.
        var request = URLRequest(url: address)
        request.timeoutInterval = 20
        let impatient = request
        try await time("A timeout on a `TestClock`", on: route) {
            async let answered = session.data(for: impatient)
            try #require(await clock.waitForSleep(endingWithin: .seconds(20), within: 10))
            await clock.advance(by: .seconds(20))
            _ = try? await answered
        }
    }

    /// Times an answer of 10 parts, one each second of the test's clock.
    @Test("A paced body")
    func pacedBody() async throws {
        let route = server.route(.get, "/start")
        route.willReturn(.parts(Array(repeating: Data(count: 100), count: 10)).paced(every: .seconds(1)))
        try await time("A body of 10 parts paced on a `TestClock`", on: route) {
            async let answered = session.data(from: address)
            // The server waits a second before each part.
            for _ in 0..<10 {
                try #require(await clock.waitForSleep(endingWithin: .seconds(1), within: 10))
                await clock.advance(by: .seconds(1))
            }
            _ = try await answered
        }
    }

    /// Times a request that follows five redirects, with no delegate and with one that lets each go
    /// on.
    @Test("A chain of five redirects", arguments: [false, true])
    func redirects(_ hasDelegate: Bool) async throws {
        for hop in 0..<5 {
            let path = hop == 0 ? "/start" : "/hop\(hop)"
            server.route(.get, path).willReturn(.redirect(to: "https://api.example.com/hop\(hop + 1)"))
        }
        let last = server.route(.get, "/hop5")
        last.willReturn(.status(204))
        let delegate = hasDelegate ? RedirectAllower() : nil
        let name = "A chain of 5 redirects, " + (hasDelegate ? "with a delegate" : "with no delegate")
        let request = URLRequest(url: address)
        try await time(name, on: last) {
            _ = try await session.data(for: request, delegate: delegate)
        }
    }

    /// Times an expectation and its check on a route with 1,000 recorded requests.
    @Test("Checking a route with 1,000 requests")
    func checkingALongRecord() async throws {
        let route = server.route(.get, "/start")
        route.willReturn(.status(204))
        for _ in 0..<Self.recorded {
            _ = try await session.data(from: address)
        }
        route.expect(times: Self.recorded, where: { request in request.method == .get })
        let name = "`verify()` of a route with 1,000 requests and an expectation"
        await Measure.time("Stub server", name, count: Self.requests, unit: "µs") {
            for _ in 0..<Self.requests {
                _ = route.verify()
            }
        }
        await Measure.time(
            "Stub server",
            "`verify()` of a server with 1,000 requests",
            count: Self.requests,
            unit: "µs"
        ) {
            for _ in 0..<Self.requests {
                _ = server.verify()
            }
        }
    }

    /// Times `body`, which sends one request that ends at `route`.
    private func time(_ name: String, on route: StubServer.Route, _ body: () async throws -> Void) async rethrows {
        try await Measure.time("Stub server", name, count: Self.requests, unit: "µs") {
            route.reset()
            for _ in 0..<Self.requests {
                try await body()
            }
        }
    }
}

/// Lets each redirect go on, as a delegate that only watches them does. `Sendable` because it holds
/// nothing.
private final class RedirectAllower: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _: URLSession,
        task _: URLSessionTask,
        willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        request
    }
}

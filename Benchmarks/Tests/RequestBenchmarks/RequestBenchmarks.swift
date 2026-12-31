//
//  RequestBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BareSession
import BenchmarkTable
import Foundation
import Testing
import Understudy
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// What a request costs through the stub server, beside the same request through the bare protocol
/// class, which answers at once: the floor `URLSession` sets.
@Suite("Requests to the stub server", .serialized)
struct RequestBenchmarks {
    /// The requests each run sends.
    private static let requests = 200

    /// The requests sent at once, where a benchmark sends several.
    private static let width = 8

    /// A small JSON answer, of 40 bytes.
    private static let profile = Data(#"{"name":"Ana","city":"Cairo","age":31  }"#.utf8)

    private let server: StubServer
    private let session: URLSession
    private let bareSession: URLSession
    private let address: URL

    init() throws {
        server = StubServer()
        session = server.session()
        bareSession = BareProtocol.session()
        address = try #require(URL(string: "https://api.example.com/me"))
    }

    /// Times a `GET` with a small JSON answer, one after another.
    @Test("A GET with a small JSON answer, one at a time")
    func smallAnswer() async throws {
        let route = server.route(.get, "/me")
        route.willReturn(.data(Self.profile))
        try await compare("A `GET` with a small JSON answer", URLRequest(url: address), on: route)
    }

    /// Times the same with 8 requests under way at once.
    @Test("A GET with a small JSON answer, 8 at once")
    func smallAnswerAtOnce() async throws {
        let route = server.route(.get, "/me")
        route.willReturn(.data(Self.profile))
        try await compare(
            "A `GET` with a small JSON answer, 8 at once",
            URLRequest(url: address),
            on: route,
            width: Self.width
        )
    }

    /// Times a request that the last of ten answers by condition fits.
    @Test("A GET that the last of ten conditions fits")
    func tenConditions() async throws {
        let route = server.route(.get, "/me")
        for place in 0..<10 {
            route.willReturn(.data(Self.profile), when: { request in request.url.query == "place=\(place)" })
        }
        let last = try #require(URL(string: "https://api.example.com/me?place=0"))
        let first = try #require(URL(string: "https://api.example.com/me?place=9"))
        try await compare("A `GET` with 10 answers by condition, the first set fits", URLRequest(url: last), on: route)
        try await compare("A `GET` with 10 answers by condition, the last set fits", URLRequest(url: first), on: route)
    }

    /// Times a request whose condition reads 5 of its 20 headers.
    @Test("A GET whose condition reads 5 headers of 20")
    func headerConditions() async throws {
        // `var` because it gains its headers.
        var request = URLRequest(url: address)
        for number in 0..<20 {
            request.setValue("value-\(number)", forHTTPHeaderField: "X-Trace-\(number)")
        }
        let route = server.route(.get, "/me")
        route.willReturn(
            .data(Self.profile),
            when: { received in
                (0..<5).allSatisfy { number in received.header("x-trace-\(number)") == "value-\(number)" }
            }
        )
        try await compare("A `GET` whose condition reads 5 headers of 20", request, on: route)
    }

    /// Times `request` through the stub server and through the bare protocol, `width` at once.
    private func compare(_ name: String, _ request: URLRequest, on route: StubServer.Route, width: Int = 1) async throws
    {
        let bareRequest = BareProtocol.asking(request, size: Self.profile.count)
        try await Measure.timeOverFloor(Measure.Row("Stub server", name, unit: "µs"), count: Self.requests) {
            try await send(bareRequest, through: bareSession, width: width)
        } _: {
            route.reset()
            try await send(request, through: session, width: width)
        }
    }

    /// Sends the run's requests through `session`, `width` at once.
    private func send(_ request: URLRequest, through session: URLSession, width: Int) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<width {
                group.addTask {
                    for _ in 0..<(Self.requests / width) {
                        _ = try await session.data(for: request)
                    }
                }
            }
            try await group.waitForAll()
        }
    }
}

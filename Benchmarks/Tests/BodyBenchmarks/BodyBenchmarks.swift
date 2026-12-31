//
//  BodyBenchmarks.swift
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

/// What large bodies cost through the stub server, beside the same bytes through the bare protocol
/// class: JSON the conditions read, an answer in parts and a download.
@Suite("Bodies through the stub server", .serialized)
struct BodyBenchmarks {
    /// The requests each run sends.
    private static let requests = 20

    /// The lines of the order whose JSON is about 100 KB.
    private static let lines = 1_000

    private let server: StubServer
    private let session: URLSession
    private let bareSession: URLSession
    private let address: URL

    init() throws {
        server = StubServer()
        session = server.session()
        bareSession = BareProtocol.session()
        address = try #require(URL(string: "https://api.example.com/orders"))
    }

    /// Times a request with a 100 KB JSON body that three conditions on its fields read.
    @Test("A POST of 100 KB of JSON that three conditions read")
    func jsonFieldConditions() async throws {
        let route = server.route(.post, "/orders")
        route.willReturn(.status(201), when: { request in request.jsonField("customer.name") == "Ana" })
        route.willReturn(.status(409), when: { request in request.jsonField("customer.city") == "Paris" })
        route.willReturn(.status(422), when: { request in request.jsonField("lines.999.count") == 0 })
        let request = try order()
        try await compare("A `POST` of 100 KB of JSON, with three `jsonField` conditions", on: route) { session in
            _ = try await session.data(for: request)
        }
    }

    /// Times a request with a 100 KB JSON body compared whole.
    @Test("A POST of 100 KB of JSON compared whole")
    func wholeBodyCondition() async throws {
        let route = server.route(.post, "/orders")
        let expected = Order(lines: Self.lines)
        route.willAnswer { request in
            try request.hasJSONBody(equalTo: expected) ? .status(201) : .status(422)
        }
        let request = try order()
        try await compare("A `POST` of 100 KB of JSON, with one `hasJSONBody(equalTo:)`", on: route) { session in
            _ = try await session.data(for: request)
        }
    }

    /// Times an answer of 100 parts of 1 KB.
    @Test("A GET answered in 100 parts")
    func answerInParts() async throws {
        let route = server.route(.get, "/orders")
        route.willReturn(.parts(Array(repeating: Data(count: 1_024), count: 100)))
        let request = BareProtocol.asking(URLRequest(url: address), size: 100 * 1_024, parts: 100)
        try await compare("A `GET` answered in 100 parts of 1 KB", on: route) { session in
            _ = try await session.data(for: request)
        }
    }

    /// Times a download of 1 MB.
    @Test("A download of 1 MB")
    func download() async throws {
        let size = 1_024 * 1_024
        let route = server.route(.get, "/orders")
        route.willReturn(.data(Data(count: size)))
        let request = BareProtocol.asking(URLRequest(url: address), size: size)
        let name = "A download of 1 MB"
        #if canImport(FoundationNetworking)
            // Linux's Foundation can't finish a download any protocol class answers, but for the
            // stub's own way around it, so there is no floor.
            try await Measure.time("Stub server", name, count: Self.requests, unit: "µs") {
                route.reset()
                try await downloads(of: request, through: session)
            }
        #else
            try await compare(name, on: route) { session in
                try await downloads(of: request, through: session, times: 1)
            }
        #endif
    }

    /// Downloads `request` through `session`, and removes each file.
    private func downloads(of request: URLRequest, through session: URLSession, times: Int = requests) async throws {
        for _ in 0..<times {
            let (file, _) = try await session.download(for: request)
            try FileManager.default.removeItem(at: file)
        }
    }

    /// The `POST` with the order as its body.
    private func order() throws -> URLRequest {
        // `var` because it gains its method and its body.
        var request = URLRequest(url: address)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Order(lines: Self.lines))
        return BareProtocol.asking(request, size: 1)
    }

    /// Times `send` through the stub server and through the bare protocol.
    private func compare(
        _ name: String,
        on route: StubServer.Route,
        _ send: (URLSession) async throws -> Void
    ) async throws {
        try await Measure.timeOverFloor(Measure.Row("Stub server", name, unit: "µs"), count: Self.requests) {
            for _ in 0..<Self.requests {
                try await send(bareSession)
            }
        } _: {
            route.reset()
            for _ in 0..<Self.requests {
                try await send(session)
            }
        }
    }
}

/// An order whose JSON is about 100 bytes a line.
private struct Order: Codable, Equatable {
    /// Who orders.
    struct Customer: Codable, Equatable {
        let name: String
        let city: String
    }

    /// One thing ordered.
    struct Line: Codable, Equatable {
        let title: String
        let note: String
        let count: Int
    }

    let customer: Customer
    let lines: [Line]

    /// An order of `lines` lines.
    init(lines: Int) {
        customer = Customer(name: "Ana", city: "Cairo")
        self.lines = (0..<lines).map { number in
            Line(title: "Book number \(number)", note: "Wrap it, and add the card to the parcel", count: number + 1)
        }
    }
}

//
//  NetworkClientTutorial.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// The tutorial's files, in the order a reader writes them: the app's files
// first, then its tests'.

/// A table someone booked.
///
/// Conformances:
/// - `Codable`, because the server sends
///   and takes it as JSON.
/// - `Equatable`, so two can be compared.
/// - `Sendable`, so it crosses to other tasks.
public struct Booking: Codable, Equatable, Sendable {
    /// Who booked it.
    public let name: String
    /// How many guests come.
    public let guests: Int

    /// Makes a booking.
    public init(name: String, guests: Int) {
        self.name = name
        self.guests = guests
    }
}

/// Why the server said no.
///
/// Conformances:
/// - `Error`, so the client throws it.
public enum BookingError: Error {
    /// No table is big enough.
    case full
    /// The guest must sign in again.
    case signedOut
    /// The server can't answer now.
    case unavailable

    /// The error a status stands for,
    /// or `nil` when the request worked.
    static func forStatus(_ status: Int?) -> BookingError? {
        switch status {
        case 200:
            return nil
        case 401:
            return .signedOut
        case 409:
            return .full
        default:
            return .unavailable
        }
    }
}

/// Asks the restaurant's server for tables.
public struct BookingClient {
    private let address: URL
    private let token: String
    private let session: URLSession

    /// Makes a client for the signed-in guest.
    public init(address: URL, token: String, session: URLSession) {
        self.address = address
        self.token = token
        self.session = session
    }

    /// The bookings for tonight.
    public func bookings() async throws -> [Booking] {
        let body = try await send(URLRequest(url: address))
        return try JSONDecoder().decode([Booking].self, from: body)
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (body, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if let error = BookingError.forStatus(status) {
            throw error
        }
        return body
    }

    /// Books a table for tonight.
    public func book(_ booking: Booking) async throws {
        // `var` because its parts are set one by one.
        var request = URLRequest(url: address)
        request.httpMethod = "POST"
        request.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )
        request.httpBody = try JSONEncoder().encode(booking)
        _ = try await send(request)
    }
}

@Suite("Tonight's bookings")
struct BookingListTests {
    let server: StubServer
    let client: BookingClient

    init() throws {
        server = StubServer()
        let address = try #require(
            URL(string: "https://api.example.com/bookings")
        )
        client = BookingClient(
            address: address,
            token: "guest",
            session: server.session()
        )
    }

    @Test("The client reads the bookings the server sends")
    func readsTheBookings() async throws {
        let expectedBookings = [
            Booking(name: "Mona", guests: 4),
            Booking(name: "Omar", guests: 2),
        ]
        server.route(.get, "/bookings")
            .willReturn(try .json(expectedBookings))

        let bookings = try await client.bookings()

        #expect(bookings == expectedBookings)
    }

    @Test("A server that is down is an error of the app's own")
    func namesAServerError() async {
        server.route(.get, "/bookings")
            .willReturn(.status(503))

        await #expect(throws: BookingError.unavailable) {
            try await client.bookings()
        }
    }

    @Test("A lost connection reaches the caller")
    func passesOnALostConnection() async {
        server.route(.get, "/bookings")
            .willThrow(URLError(.notConnectedToInternet))

        await #expect(throws: URLError.self) {
            try await client.bookings()
        }
    }
}

@Suite("Booking a table")
struct BookATableTests {
    let server: StubServer
    let client: BookingClient

    init() throws {
        server = StubServer()
        let address = try #require(
            URL(string: "https://api.example.com/bookings")
        )
        client = BookingClient(
            address: address,
            token: "guest",
            session: server.session()
        )
    }

    @Test("The booking goes out with the guest's token")
    func sendsTheBooking() async throws {
        let bookRoute = server.route(.post, "/bookings")
        bookRoute.willReturn(.status(200))

        try await client.book(Booking(name: "Mona", guests: 4))

        let request = try #require(bookRoute.lastCall)
        #expect(request.bearerToken == "guest")
        #expect(request.jsonField("name") == "Mona")
        #expect(request.jsonField("guests") == 4)
    }

    @Test("Only the party that is too big is refused")
    func refusesABigParty() async throws {
        let bookRoute = server.route(.post, "/bookings")
        bookRoute.willReturn(.status(200))
        bookRoute.willReturn(
            .status(409),
            when: { request in
                request.jsonField("guests") == 12
            }
        )

        try await client.book(Booking(name: "Mona", guests: 4))
        await #expect(throws: BookingError.full) {
            try await client.book(Booking(name: "Omar", guests: 12))
        }
    }

    @Test("An old token asks the guest to sign in again")
    func asksToSignInAgain() async {
        server.route(.post, "/bookings")
            .willReturn(.unauthorized(.invalidToken))

        await #expect(throws: BookingError.signedOut) {
            try await client.book(Booking(name: "Mona", guests: 4))
        }
    }
}

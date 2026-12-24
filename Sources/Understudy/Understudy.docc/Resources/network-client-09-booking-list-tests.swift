//
//  network-client-09-booking-list-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Restaurant
import Testing
import UnderstudyHTTP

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

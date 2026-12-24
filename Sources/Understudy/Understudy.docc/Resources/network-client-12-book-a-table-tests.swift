//
//  network-client-12-book-a-table-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Restaurant
import Testing
import UnderstudyHTTP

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

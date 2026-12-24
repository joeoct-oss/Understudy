//
//  BookshopClientTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Foundation
import Testing
import Understudy
import UnderstudyHTTP

/// The client's promises: it reads what the server really sends, tries again when the server is
/// busy, and gives up in the app's own words.
@Suite("The bookshop's client", .timeLimit(.minutes(1)))
struct BookshopClientTests {
    let clock: TestClock
    let server: StubServer
    let client: BookshopClient

    init() throws {
        clock = TestClock()
        server = StubServer()
        let address = try #require(URL(string: "https://api.example.com"))
        client = BookshopClient(
            address: address,
            session: server.session(),
            clock: clock
        )
    }

    @Test("The client reads the books a real answer holds")
    func readsARecordedAnswer() async throws {
        let searchRoute = server.route(.get, "/books")
        searchRoute.willReturn(
            try .fixture(named: "books", in: .module)
        )

        let books = try await client.books(matching: "cairo & emma")

        let expectedTitles = ["The Cairo Trilogy", "Emma"]
        #expect(books.map(\.title) == expectedTitles)
        #expect(books.last?.priceInCents == 905)
        let request = try #require(searchRoute.lastCall)
        #expect(request.url.query == "search=cairo%20%26%20emma")
    }

    @Test("A busy server is asked again after a second")
    func triesAgainWhenBusy() async throws {
        let searchRoute = server.route(.get, "/books")
        let books = [Book.sample(title: "Emma")]
        let body = try snakeCaseJSON(books)
        searchRoute.willGiveNext(
            .success(.status(503)),
            then: .success(.data(body))
        )

        async let found = client.books(matching: "emma")
        try #require(
            await clock.waitForSleep(endingWithin: .seconds(1), within: 10)
        )
        await clock.advance(by: .seconds(1))

        #expect(try await found == books)
        #expect(searchRoute.callCount == 2)
    }

    @Test("A server that stays busy is asked three times")
    func givesUpAfterThreeTries() async throws {
        let searchRoute = server.route(.get, "/books")
        searchRoute.willReturn(.status(503))

        async let failure = failure(searching: "emma")
        for seconds in 1...2 {
            try #require(
                await clock.waitForSleep(endingWithin: .seconds(seconds), within: 10)
            )
            await clock.advance(by: .seconds(seconds))
        }

        #expect(await failure == .busy)
        #expect(searchRoute.callCount == 3)
    }

    @Test("A status the app doesn't know is not tried again")
    func passesOnAnUnknownStatus() async {
        let searchRoute = server.route(.get, "/books")
        searchRoute.willReturn(.status(418))

        await #expect(throws: BookshopError.unexpectedStatus(418)) {
            try await client.books(matching: "emma")
        }
        #expect(searchRoute.callCount == 1)
    }

    // Why the search fails, or `nil` when it finds books.
    private func failure(searching text: String) async -> BookshopError? {
        do {
            _ = try await client.books(matching: text)
            return nil
        } catch {
            return error as? BookshopError
        }
    }

    // The books as the server writes them, with keys such as `price_in_cents`.
    private func snakeCaseJSON(_ books: [Book]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(books)
    }
}

//
//  SearchScreenTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Testing
import Understudy

/// The search screen's promises: it waits for the reader to stop typing, shows what it is doing,
/// and never lets an old answer replace a newer one.
@MainActor
@Suite("The search screen", .timeLimit(.minutes(1)))
struct SearchScreenTests {
    let search: SpySearch
    let clock: TestClock
    let screen: SearchScreen

    init() {
        search = SpySearch()
        clock = TestClock()
        screen = SearchScreen(search: search, clock: clock)
    }

    @Test("Typing fast searches once, for the last text")
    func searchesOnceForTheLastText() async throws {
        async let first: Void = screen.type("cai")
        try #require(await clock.waitForSleep(endingWithin: .milliseconds(300), within: 10))
        await clock.advance(by: .milliseconds(200))
        async let second: Void = screen.type("cairo")
        while screen.text != "cairo" {
            await Task.yield()
        }
        // The first text's 300 milliseconds end here, and it isn't searched.
        await clock.advance(by: .milliseconds(100))
        await first
        await stopTyping()
        await second

        let expectedTexts = ["cairo"]
        #expect(search.booksSpy.calls == expectedTexts)
    }

    @Test("The list says it is searching until the books come")
    func showsTheSearch() async {
        let books = Book.samples(2)
        let answer = search.booksSpy.holdNextCall()
        async let typing: Void = screen.type("emma")
        await stopTyping()

        await answer.arrived(within: 10)
        #expect(screen.state == .searching)

        answer.resume(returning: books)
        await typing
        #expect(screen.state == .found(books))
    }

    @Test("An old answer never replaces a newer one")
    func keepsTheNewestAnswer() async {
        let oldBooks = [Book.sample(title: "The Cairo Trilogy")]
        let newBooks = [Book.sample(title: "Emma")]
        search.booksSpy.willReturn(newBooks)
        let oldAnswer = search.booksSpy.holdNextCall()

        async let oldSearch: Void = screen.type("cairo")
        await stopTyping()
        await oldAnswer.arrived(within: 10)
        async let newSearch: Void = screen.type("emma")
        await stopTyping()
        await newSearch
        oldAnswer.resume(returning: oldBooks)
        await oldSearch

        #expect(screen.state == .found(newBooks))
    }

    @Test("A search that fails says so")
    func showsAFailure() async {
        search.booksSpy.willThrow(BookshopError.busy)

        async let typing: Void = screen.type("emma")
        await stopTyping()
        await typing

        #expect(screen.state == .failed)
    }

    // Waits until the screen counts its 300 milliseconds, then lets them pass. It never throws: a
    // test that left early would wait forever for a search whose answer it still holds.
    private func stopTyping() async {
        #expect(await clock.waitForSleep(endingWithin: .milliseconds(300), within: 10))
        await clock.advance(by: .milliseconds(300))
    }
}

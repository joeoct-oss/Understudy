//
//  StreamFeedsTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// A spy answers each call with a stream of its own, and the test finds its feed.
@Suite("Spies that feed a stream", .timeLimit(.minutes(2)))
struct StreamFeedsTests {
    // The error the tests script.
    private enum PriceError: Error, Equatable {
        case offline
    }

    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    let feeds: StreamFeeds<StreamFeed<Int>>
    let spy: Spy<String, AsyncStream<Int>>

    init() {
        feeds = StreamFeeds<StreamFeed<Int>>()
        spy = Spy(feeding: feeds)
    }

    // A stream of one value, built up front, as a test without a feed scripts it.
    private static func stream(of value: Int) -> AsyncStream<Int> {
        AsyncStream { continuation in
            continuation.yield(value)
            continuation.finish()
        }
    }

    // Every value of `stream`, once it ends.
    private static func values(of stream: AsyncStream<Int>) async -> [Int] {
        // `var` because the loop adds each value.
        var values: [Int] = []
        for await value in stream {
            values.append(value)
        }
        return values
    }

    @Test("Each call gets a feed of its own, in the order of the calls")
    func eachCallGetsItsOwnFeed() async throws {
        let first = spy("ACME")
        let second = spy("INIT")
        try #require(feeds.all.count == 2)

        feeds.all[0].yield(1)
        feeds.last?.yield(2)
        for feed in feeds.all {
            feed.finish()
        }

        let firstExpected = [1]
        let secondExpected = [2]
        #expect(await Self.values(of: first) == firstExpected)
        #expect(await Self.values(of: second) == secondExpected)
    }

    @Test("There is no feed before the first call")
    func noFeedBeforeTheFirstCall() {
        #expect(feeds.all.isEmpty)
        #expect(feeds.last == nil)
    }

    @Test("A test that waits for a call finds its feed at once")
    func feedIsThereOnceTheCallIsSeen() async throws {
        for _ in 0..<200 {
            let racingFeeds = StreamFeeds<StreamFeed<Int>>()
            let racingSpy = Spy<Int, AsyncStream<Int>>(feeding: racingFeeds)
            let reading = Task {
                await Self.values(of: racingSpy(7))
            }

            _ = await racingSpy.nextCall(within: callWindow)
            let feed = try #require(racingFeeds.last)
            feed.finish()

            #expect(await reading.value.isEmpty)
        }
    }

    @Test("A spy given a first answer returns it, and makes no feed")
    func firstAnswerWins() async {
        let answered = Spy<String, AsyncStream<Int>>(returning: Self.stream(of: 5), feeding: feeds)

        let values = await Self.values(of: answered("ACME"))

        let expected = [5]
        #expect(values == expected)
        #expect(feeds.all.isEmpty)
    }

    @Test("A scripted stream is returned in place of a feed's, and the queue goes back to feeds")
    func scriptedStreamStillWins() async {
        spy.willReturnNext(Self.stream(of: 5))
        let queued = await Self.values(of: spy("ACME"))
        _ = spy("ACME")
        let feedsAfterQueue = feeds.all.count
        spy.willReturn(Self.stream(of: 6))
        let scripted = await Self.values(of: spy("ACME"))

        let queuedExpected = [5]
        let scriptedExpected = [6]
        #expect(queued == queuedExpected)
        #expect(feedsAfterQueue == 1)
        #expect(scripted == scriptedExpected)
        #expect(feeds.all.count == 1)
    }

    @Test("Resetting the spy finishes the open feeds and forgets them, and the next call gets a new one")
    func resetFinishesOpenFeeds() async throws {
        let stream = spy("ACME")
        let reading = Task {
            await Self.values(of: stream)
        }
        try await feeds.last?.untilListening(within: callWindow)

        spy.reset()

        #expect(await reading.value.isEmpty)
        #expect(feeds.all.isEmpty)
        _ = spy("INIT")
        #expect(feeds.all.count == 1)
    }

    @Test("A call made while the spy resets keeps its feed, or is forgotten with it")
    func callsAndFeedsAreForgottenTogether() async {
        for _ in 0..<300 {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<3 {
                    group.addTask { [spy] in
                        for _ in 0..<40 {
                            _ = spy("ACME")
                        }
                    }
                }
                group.addTask { [spy] in
                    spy.reset()
                }
            }
            #expect(spy.callCount == feeds.all.count)
        }
    }

    @Test("A held call's feed is there while the test holds it")
    func heldCallHasItsFeed() async throws {
        let held = spy.holdNextCall()
        let reading = Task { [spy] in
            await Self.values(of: spy.respond(to: "ACME"))
        }

        _ = await held.arrived(within: callWindow)
        let feed = try #require(feeds.last)
        held.resumeWithScriptedAnswer()
        feed.yield(3)
        feed.finish()

        let expected = [3]
        #expect(await reading.value == expected)
    }

    @Test("A throwing spy feeds a throwing stream, until the test scripts an error")
    func throwingSpyFeedsAThrowingStream() async throws {
        let throwingFeeds = StreamFeeds<ThrowingStreamFeed<Int>>()
        let throwingSpy = ThrowingSpy<Void, AsyncThrowingStream<Int, any Error>>(feeding: throwingFeeds)

        let stream = try throwingSpy()
        throwingFeeds.last?.finish(throwing: PriceError.offline)
        throwingSpy.willThrow(PriceError.offline)

        await #expect(throws: PriceError.offline) {
            for try await _ in stream { }
        }
        #expect(throws: PriceError.offline) {
            _ = try throwingSpy()
        }
        #expect(throwingFeeds.all.count == 1)
    }

    @Test("A throwing spy given a first answer returns it")
    func throwingSpyFirstAnswerWins() async throws {
        let answered = ThrowingSpy<Void, AsyncStream<Int>>(returning: Self.stream(of: 5), feeding: feeds)

        let values = await Self.values(of: try answered())

        let expected = [5]
        #expect(values == expected)
        #expect(feeds.all.isEmpty)
    }
}

#if compiler(>=6.1)
    /// `.verifiesMocks` finishes the feeds a test left open. The tests run a body through the
    /// trait's own `provideScope`, as Swift Testing does, and read the streams after it.
    @Suite("Stream feeds left open", .timeLimit(.minutes(2)))
    struct OpenStreamFeedTests {
        // A value whose release a test can see.
        private final class Quote: Sendable { }

        // A feed of the test's own, which no `.verifiesMocks` list knows about by itself.
        private final class OwnFeed: SpyFeed, Sendable {
            let stream: AsyncStream<Int>
            private let continuation: AsyncStream<Int>.Continuation

            init() {
                (stream, continuation) = AsyncStream.makeStream()
            }

            func finish() {
                continuation.finish()
            }
        }

        // A spy that two tests use, as they do a static one, with the feeds it makes.
        private struct SharedPrices: Sendable {
            let spy: Spy<Void, AsyncStream<Int>>
            let feeds: StreamFeeds<StreamFeed<Int>>
        }

        // Swift Testing makes a new suite instance for each test, so no test shares this.
        let trait: VerifiesMocks

        init() {
            trait = .verifiesMocks
        }

        @Test("A feed left open is finished when a test with .verifiesMocks ends")
        func openFeedIsFinishedAtTestEnd() async throws {
            let test = try #require(Test.current)
            let readings = Spy<Task<Int, any Error>, Void>()

            try await trait.provideScope(for: test, testCase: nil) {
                let feed = StreamFeed<Int>()
                let throwingFeed = ThrowingStreamFeed<Int>()
                feed.yield(1)
                readings(Task { await feed.stream.reduce(0, +) })
                readings(Task { try await throwingFeed.stream.reduce(0, +) })
            }

            let sums = [try await readings.calls[0].value, try await readings.calls[1].value]
            let expected = [1, 0]
            #expect(sums == expected)
        }

        @Test("The feed of a call made in a detached task is finished too, and stays in the list")
        func detachedCallsFeedIsFinished() async throws {
            let test = try #require(Test.current)
            let readings = Spy<Task<Int, Never>, Void>()

            try await trait.provideScope(for: test, testCase: nil) {
                let feeds = StreamFeeds<StreamFeed<Int>>()
                let spy = Spy<Void, AsyncStream<Int>>(feeding: feeds)
                let reading = Task.detached { await spy().reduce(0, +) }
                readings(reading)
                _ = await spy.nextCall(within: callWindow)
                #expect(feeds.all.count == 1)
            }

            #expect(await readings.calls[0].value == 0)
        }

        @Test("The feed of a spy made before the test is finished too")
        func earlierSpysFeedIsFinished() async throws {
            let test = try #require(Test.current)
            let feeds = StreamFeeds<StreamFeed<Int>>()
            let spy = Spy<Void, AsyncStream<Int>>(feeding: feeds)
            let answers = Spy<AsyncStream<Int>, Void>()

            try await trait.provideScope(for: test, testCase: nil) {
                answers(spy())
                feeds.last?.yield(1)
            }

            #expect(await answers.calls[0].reduce(0, +) == 1)
        }

        @Test("A test that ends leaves open the feeds another running test's calls got from a spy they share")
        func otherTestsFeedStaysOpen() async throws {
            let test = try #require(Test.current)
            let trait = trait
            let shared = Spy<SharedPrices, Void>()
            let otherCall = Spy<Void, Void>()

            try await trait.provideScope(for: test, testCase: nil) {
                // Ends first, and is the one that made the list.
                async let shorterTest: Void = trait.provideScope(for: test, testCase: nil) {
                    let feeds = StreamFeeds<StreamFeed<Int>>()
                    shared(SharedPrices(spy: Spy(feeding: feeds), feeds: feeds))
                    _ = await otherCall.nextCall(within: callWindow)
                }
                let prices = try #require(await shared.nextCall(within: callWindow))
                let stream = prices.spy()
                otherCall()
                try await shorterTest

                prices.feeds.last?.yield(1)
                prices.feeds.last?.finish()

                #expect(await stream.reduce(0, +) == 1)
            }
        }

        @Test("The test whose call got it finishes a feed of another type, in a list it didn't make")
        func ownKindOfFeedIsFinished() async throws {
            let test = try #require(Test.current)
            let trait = trait
            let answers = Spy<AsyncStream<Int>, Void>()

            try await trait.provideScope(for: test, testCase: nil) {
                let feeds = StreamFeeds<OwnFeed>()
                let spy = Spy<Void, AsyncStream<Int>>(feeding: feeds)
                try await trait.provideScope(for: test, testCase: nil) {
                    answers(spy())
                }

                #expect(await answers.calls[0].reduce(0, +) == 0)
            }
        }

        @Test("Resetting a spy lets go of the values nobody read, while the test goes on")
        func resetReleasesUnreadValues() async throws {
            let test = try #require(Test.current)

            try await trait.provideScope(for: test, testCase: nil) {
                let feeds = StreamFeeds<StreamFeed<Quote>>()
                let spy = Spy<Void, AsyncStream<Quote>>(feeding: feeds)
                // `var` because it is weak: it becomes `nil` once nothing holds the quote.
                weak var unread: Quote?
                do {
                    let quote = Quote()
                    unread = quote
                    _ = spy()
                    feeds.last?.yield(quote)
                }
                #expect(unread != nil)

                spy.reset()

                #expect(unread == nil)
            }
        }

        @Test("Feeds that many tasks make at once are all finished")
        func feedsMadeAtOnceAreAllFinished() async throws {
            let test = try #require(Test.current)
            let feedsOfTasks = (0..<8).map { _ in StreamFeeds<StreamFeed<Int>>() }
            let callsOfEach = 500

            try await trait.provideScope(for: test, testCase: nil) {
                await withTaskGroup(of: Void.self) { group in
                    for feeds in feedsOfTasks {
                        group.addTask {
                            let spy = Spy<Void, AsyncStream<Int>>(feeding: feeds)
                            for _ in 0..<callsOfEach {
                                _ = spy()
                            }
                        }
                    }
                }
            }

            for feeds in feedsOfTasks {
                #expect(feeds.all.count == callsOfEach)
                let last = try #require(feeds.last)
                #expect(await last.stream.reduce(0, +) == 0)
            }
        }

        @Test("Code that calls again once the test has ended gets a stream that stays open")
        func callAfterTheTestEndsStaysOpen() async throws {
            let test = try #require(Test.current)
            let feeds = StreamFeeds<StreamFeed<Int>>()
            let spy = Spy<Void, AsyncStream<Int>>(feeding: feeds)
            let readings = Spy<Task<Int, Never>, Void>()

            try await trait.provideScope(for: test, testCase: nil) {
                let first = spy()
                let reading = Task {
                    _ = await first.reduce(0, +)
                    return await spy().reduce(0, +)
                }
                readings(reading)
            }

            _ = await spy.nextCall(within: callWindow)
            _ = await spy.nextCall(within: callWindow)
            let late = try #require(feeds.last)
            try await late.untilListening(within: callWindow)
            late.yield(1)
            late.finish()
            #expect(await readings.calls[0].value == 1)
        }

        @Test("Code still running when the test ends can make another feed")
        func feedCanBeMadeAfterTheTestEnds() async throws {
            let test = try #require(Test.current)
            let readings = Spy<Task<Int, Never>, Void>()

            try await trait.provideScope(for: test, testCase: nil) {
                let feed = StreamFeed<Int>()
                let reading = Task {
                    _ = await feed.stream.reduce(0, +)
                    let next = StreamFeed<Int>()
                    next.yield(1)
                    next.finish()
                    return await next.stream.reduce(0, +)
                }
                readings(reading)
            }

            #expect(await readings.calls[0].value == 1)
        }
    }
#endif

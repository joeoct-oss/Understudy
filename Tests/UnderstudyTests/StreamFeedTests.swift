//
//  StreamFeedTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// A test feeds a stream one value at a time, ends it when it chooses, and waits until the code
/// under test is listening.
@Suite("Feeding a stream", .timeLimit(.minutes(2)))
struct StreamFeedTests {
    // The error the tests end a stream with.
    private enum PriceError: Error, Equatable {
        case offline
    }

    // A value that can't cross tasks on its own.
    private final class Receipt {
        let total: Int

        init(total: Int) {
            self.total = total
        }
    }

    // How long a test waits for something that must not happen.
    private static let shortWait = 0.05

    // How many times a test that races a feed against its reader runs.
    private static let raceRuns = 200

    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    let feed: StreamFeed<Int>
    let throwingFeed: ThrowingStreamFeed<Int>

    init() {
        feed = StreamFeed<Int>()
        throwingFeed = ThrowingStreamFeed<Int>()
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

    // Every value of `stream`, once it ends, or the error it ends with.
    private static func values(of stream: AsyncThrowingStream<Int, any Error>) async throws -> [Int] {
        // `var` because the loop adds each value.
        var values: [Int] = []
        for try await value in stream {
            values.append(value)
        }
        return values
    }

    @Test("Values reach the listener in the order the test yields them, then the loop ends")
    func feedYieldsInOrder() async throws {
        let reading = Task { [stream = feed.stream] in
            await Self.values(of: stream)
        }

        try await feed.untilListening(within: callWindow)
        feed.yield(10)
        feed.yield(11)
        feed.yield(12)
        feed.finish()
        let values = await reading.value

        let expected = [10, 11, 12]
        #expect(values == expected)
    }

    @Test("Values yielded before anyone listens wait for the listener")
    func valuesWaitForTheListener() async {
        feed.yield(10)
        feed.yield(11)
        feed.finish()

        let values = await Self.values(of: feed.stream)

        let expected = [10, 11]
        #expect(values == expected)
    }

    @Test("The listener gets each value while the stream is still open")
    func listenerGetsAValueBeforeTheStreamEnds() async throws {
        let shown = Spy<Int, Void>()
        let reading = Task { [stream = feed.stream] in
            for await price in stream {
                shown(price)
            }
        }

        feed.yield(10)
        let first = await shown.nextCall(within: callWindow)
        feed.yield(11)
        let second = await shown.nextCall(within: callWindow)
        feed.finish()
        await reading.value

        #expect(first == 10)
        #expect(second == 11)
        #expect(shown.callCount == 2)
    }

    @Test("Waiting for a listener throws while nothing reads the stream, and returns once something does")
    func untilListeningWaitsForIteration() async throws {
        await #expect(throws: StreamNotListenedTo.self) {
            try await feed.untilListening(within: Self.shortWait)
        }

        let reading = Task { [stream = feed.stream] in
            await Self.values(of: stream)
        }
        try await feed.untilListening(within: callWindow)
        // The stream has a listener now, so this returns at once.
        try await feed.untilListening(within: 0)
        feed.finish()

        #expect(await reading.value.isEmpty)
    }

    @Test("The error of a stream nobody listens to says how long the test waited")
    func notListenedToSaysHowLong() {
        let error = StreamNotListenedTo(seconds: 0.5)

        #expect(String(describing: error) == "Nothing read the feed's stream within 0.5 seconds.")
    }

    @Test("Every wait for a listener ends when the first one comes")
    func everyWaitForAListenerEnds() async throws {
        async let firstWait: Void = throwingFeed.untilListening(within: callWindow)
        async let secondWait: Void = throwingFeed.untilListening(within: callWindow)
        throwingFeed.finish()

        let values = try await Self.values(of: throwingFeed.stream)
        _ = try await (firstWait, secondWait)

        #expect(values.isEmpty)
    }

    @Test("A throwing feed's error ends the listener's loop, after the values before it")
    func finishThrowingReachesListener() async throws {
        let shown = Spy<Int, Void>()
        let reading = Task { [stream = throwingFeed.stream] in
            for try await price in stream {
                shown(price)
            }
        }

        try await throwingFeed.untilListening(within: callWindow)
        throwingFeed.yield(10)
        throwingFeed.finish(throwing: PriceError.offline)

        await #expect(throws: PriceError.offline) {
            try await reading.value
        }
        let expected = [10]
        #expect(shown.calls == expected)
    }

    @Test("A throwing stream that ended before anyone listened throws its error once, then ends")
    func errorIsThrownOnce() async throws {
        throwingFeed.yield(10)
        throwingFeed.finish(throwing: PriceError.offline)
        // `var` because each `next()` changes the iterator.
        var iterator = throwingFeed.stream.makeAsyncIterator()

        let value = try await iterator.next()
        // Not `#expect(throws:)`, whose closure would keep the iterator from the call after it.
        let thrown: PriceError?
        do {
            _ = try await iterator.next()
            thrown = nil
        } catch {
            thrown = error as? PriceError
        }
        let afterError = try await iterator.next()

        #expect(value == 10)
        #expect(thrown == .offline)
        #expect(afterError == nil)
    }

    @Test("A throwing feed can also end normally")
    func throwingFeedEndsNormally() async throws {
        throwingFeed.yield(10)
        throwingFeed.finish()

        let values = try await Self.values(of: throwingFeed.stream)

        let expected = [10]
        #expect(values == expected)
    }

    @Test("Only the first end counts, and a value yielded after it is dropped")
    func onlyTheFirstEndCounts() async throws {
        throwingFeed.yield(10)
        throwingFeed.finish()
        throwingFeed.finish(throwing: PriceError.offline)
        throwingFeed.yield(11)

        let values = try await Self.values(of: throwingFeed.stream)

        let expected = [10]
        #expect(values == expected)
    }

    @Test("Cancelling the listener ends its loop")
    func cancellingTheListenerEndsItsLoop() async throws {
        let reading = Task { [stream = feed.stream] in
            await Self.values(of: stream)
        }
        let throwingReading = Task { [stream = throwingFeed.stream] in
            try await Self.values(of: stream)
        }
        try await feed.untilListening(within: callWindow)
        try await throwingFeed.untilListening(within: callWindow)

        reading.cancel()
        throwingReading.cancel()

        #expect(await reading.value.isEmpty)
        #expect(try await throwingReading.value.isEmpty)
    }

    @Test("Ending the stream ends the loop of every task that reads it")
    func everyReaderEnds() async throws {
        let readings = (0..<3).map { _ in
            Task { [stream = throwingFeed.stream] in
                try await Self.values(of: stream)
            }
        }

        try await throwingFeed.untilListening(within: callWindow)
        throwingFeed.finish()

        for reading in readings {
            #expect(try await reading.value.isEmpty)
        }
    }

    @Test("A feed carries values that aren't Sendable")
    func feedCarriesNonSendableValues() async {
        let receipts = StreamFeed<Receipt>()
        receipts.yield(Receipt(total: 12))
        receipts.finish()

        // `var` because the loop adds each total.
        var totals: [Int] = []
        for await receipt in receipts.stream {
            totals.append(receipt.total)
        }

        let expected = [12]
        #expect(totals == expected)
    }

    @Test("Every value arrives in order when the test yields while the listener reads")
    func noValueIsLostInARace() async throws {
        let expected = Array(0..<20)
        for _ in 0..<Self.raceRuns {
            let racingFeed = StreamFeed<Int>()
            async let reading = Self.values(of: racingFeed.stream)
            async let listening: Void = racingFeed.untilListening(within: callWindow)
            for value in expected {
                racingFeed.yield(value)
            }
            racingFeed.finish()

            let values = await reading
            try await listening

            #expect(values == expected)
        }
    }
}

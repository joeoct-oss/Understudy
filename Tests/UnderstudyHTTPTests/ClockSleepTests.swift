//
//  ClockSleepTests.swift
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

/// A test moves the server's clock by the sleeps a request starts on it, with
/// `waitForSleep(endingWithin:within:)` and `advance(by:)`, so each request starts the ones its
/// answer and its timeout need, and no others.
@Suite("The sleeps a request starts on the server's clock")
struct ClockSleepTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with
    // another.
    let clock: SleepRecordingClock
    let server: StubServer
    let pricesRoute: StubServer.Route

    init() {
        clock = SleepRecordingClock()
        server = StubServer(clock: clock)
        pricesRoute = server.route(.get, "/prices")
    }

    @Test("A plain answer starts one sleep, the request's timeout")
    func plainAnswerSleepsForItsTimeout() async throws {
        pricesRoute.willReturn(.status(204))

        let status = try await fetchPrices(through: server.session())

        #expect(status == 204)
        let timeoutOnly: [Duration] = [.seconds(300)]
        #expect(clock.sleepEnds == timeoutOnly)
    }

    @Test("A delayed answer starts two sleeps from the request's start, its delay and the timeout")
    func delayedAnswerSleepsForItsDelay() async throws {
        pricesRoute.willReturn(.status(204).delayed(by: .seconds(200)))
        let session = server.session()

        let fetching = Task {
            try await fetchPrices(through: session)
        }
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await clock.testClock.waitForSleep(endingWithin: .seconds(200), within: requestWindow))
        await clock.testClock.advance(by: .seconds(200))

        #expect(try await fetching.value == 204)
        let delayAndTimeout: [Duration] = [.seconds(200), .seconds(300)]
        #expect(clock.sleepEnds == delayAndTimeout)
    }

    @Test("A paced answer starts a sleep for each part, counted from when it was given, beside the timeout")
    func pacedAnswerSleepsForEachPart() async throws {
        let prices = ["10.5", "10.7"]
        pricesRoute.willReturn(.lines(prices).paced(every: .seconds(5)))
        let session = server.session()

        let fetching = Task {
            try await fetchPrices(through: session)
        }
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        for _ in 1...2 {
            try #require(await clock.testClock.waitForSleep(endingWithin: .seconds(5), within: requestWindow))
            await clock.testClock.advance(by: .seconds(5))
        }

        #expect(try await fetching.value == 200)
        let partsAndTimeout: [Duration] = [.seconds(5), .seconds(10), .seconds(300)]
        #expect(clock.sleepEnds == partsAndTimeout)
    }

    /// The status `/prices` answers a request with, whose timeout is 300 seconds.
    func fetchPrices(through session: URLSession) async throws -> Int {
        try await fetch("https://api.example.com/prices", through: session, timeout: 300).status
    }
}

/// A `TestClock` that also keeps when each sleep on it ends, as the code under test asked for it.
///
/// Conformances:
/// - `Clock`, so a `StubServer` takes it. `Sendable` comes with it: both stored values are.
struct SleepRecordingClock: Clock {
    /// The clock the test moves.
    let testClock: TestClock

    /// Records each sleep's end.
    private let sleeps: Spy<TestClock.Instant, Void>

    /// When each sleep ends, from the clock's zero, earliest first: the tasks that start them run
    /// side by side, so the order they start in says nothing.
    var sleepEnds: [Duration] {
        sleeps.calls.map(\.offset).sorted()
    }

    /// The test clock's time.
    var now: TestClock.Instant {
        testClock.now
    }

    /// The test clock's resolution.
    var minimumResolution: Duration {
        testClock.minimumResolution
    }

    init() {
        testClock = TestClock()
        sleeps = Spy<TestClock.Instant, Void>()
    }

    /// Records the sleep, then sleeps on the test clock.
    func sleep(until deadline: TestClock.Instant, tolerance: Duration?) async throws {
        sleeps(deadline)
        try await testClock.sleep(until: deadline, tolerance: tolerance)
    }
}

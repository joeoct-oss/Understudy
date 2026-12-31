//
//  TimeoutTests.swift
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

/// A request whose answer isn't given within its timeout on the server's clock fails as timed out,
/// whether the answer is delayed or held, and no test waits on real time for it.
@Suite("Timeouts on the server's clock")
struct TimeoutTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with
    // another.
    let clock: TestClock
    let server: StubServer
    let profileRoute: StubServer.Route

    // What each request in a test ended with, in order: `nil` for an answer, or its error's code.
    let endings: Spy<URLError.Code?, Void>

    init() {
        clock = TestClock()
        endings = Spy<URLError.Code?, Void>()
        server = StubServer(clock: clock)
        profileRoute = server.route(.get, "/me")
    }

    @Test("A delay past the request's timeout fails it as timed out when the clock reaches the timeout")
    func delayPastTheTimeoutTimesOut() async throws {
        profileRoute.willReturn(.status(200).delayed(by: .seconds(450)))

        let fetching = fetchProfile(through: server.session(), timeout: 300)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(299))
        let endedEarly = endings.wasCalled
        await clock.advance(by: .seconds(1))
        await fetching.value

        #expect(!endedEarly)
        let timedOut: [URLError.Code?] = [.timedOut]
        #expect(endings.calls == timedOut)
    }

    @Test("A delay within the request's timeout answers once the clock reaches the delay")
    func delayWithinTheTimeoutAnswers() async throws {
        profileRoute.willReturn(.status(204).delayed(by: .seconds(200)))
        let session = server.session()

        let fetching = Task {
            try await fetch("https://api.example.com/me", through: session, timeout: 300).status
        }
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(200))

        #expect(try await fetching.value == 204)
    }

    @Test("A held call not resumed by the timeout fails as timed out, and a later resume changes nothing")
    func heldCallTimesOut() async throws {
        let held = profileRoute.holdNextCall()

        let fetching = fetchProfile(through: server.session(), timeout: 300)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await held.arrived(within: requestWindow) != nil)
        await clock.advance(by: .seconds(300))
        await fetching.value
        held.resume(returning: .status(200))

        let timedOut: [URLError.Code?] = [.timedOut]
        #expect(endings.calls == timedOut)
        #expect(profileRoute.callCount == 1)
        #expect(server.verify().isEmpty)
    }

    @Test("A timed out request is in its route's calls")
    func timedOutCallIsRecorded() async throws {
        profileRoute.willReturn(.status(200).delayed(by: .seconds(450)))

        let fetching = fetchProfile(through: server.session(), timeout: 300)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(300))
        await fetching.value

        let profilePaths = ["/me"]
        #expect(profileRoute.calls.map(\.url.path) == profilePaths)
    }

    @Test("A timeout set only on the session's configuration is used")
    func configurationTimeoutIsUsed() async throws {
        profileRoute.willReturn(.status(200).delayed(by: .seconds(450)))

        let fetching = fetchProfile(through: session(withTimeout: 250))
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(249))
        let endedEarly = endings.wasCalled
        await clock.advance(by: .seconds(1))
        await fetching.value

        #expect(!endedEarly)
        let timedOut: [URLError.Code?] = [.timedOut]
        #expect(endings.calls == timedOut)
    }

    @Test("The request's own timeout comes before the configuration's")
    func requestTimeoutComesFirst() async throws {
        profileRoute.willReturn(.status(200).delayed(by: .seconds(450)))

        let fetching = fetchProfile(through: session(withTimeout: 250), timeout: 100)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(100))
        await fetching.value

        let timedOut: [URLError.Code?] = [.timedOut]
        #expect(endings.calls == timedOut)
    }

    @Test("A delay counts from when a route's async answer is given, not from the request")
    func delayCountsFromAnAsyncAnswer() async throws {
        profileRoute.willAnswer { [clock] _ in
            await clock.advance(by: .seconds(200))
            return .status(200).delayed(by: .seconds(200))
        }

        let fetching = fetchProfile(through: server.session(), timeout: 1000)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        // The delay ends 400 seconds after the request. Counted from the request, it would be over
        // as the answer is given, and nothing would sleep.
        try #require(await clock.waitForSleep(endingWithin: .seconds(400), within: requestWindow))
        await clock.advance(by: .seconds(200))
        await fetching.value

        let answered: [URLError.Code?] = [nil]
        #expect(endings.calls == answered)
    }

    @Test("A delay counts from when the test resumes a held call, not from the request")
    func delayCountsFromAResumedCall() async throws {
        let held = profileRoute.holdNextCall()

        let fetching = fetchProfile(through: server.session(), timeout: 1000)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await held.arrived(within: requestWindow) != nil)
        await clock.advance(by: .seconds(200))
        held.resume(returning: .status(200).delayed(by: .seconds(200)))
        // The delay ends 400 seconds after the request. Counted from the request, it would be over
        // as the call is resumed, and nothing would sleep.
        try #require(await clock.waitForSleep(endingWithin: .seconds(200), within: requestWindow))
        await clock.advance(by: .seconds(200))
        await fetching.value

        let answered: [URLError.Code?] = [nil]
        #expect(endings.calls == answered)
    }

    @Test("A request that names no timeout times out after 60 seconds, as URLSession's default")
    func defaultTimeoutIsSixtySeconds() async throws {
        profileRoute.willReturn(.status(200).delayed(by: .seconds(90)))

        let fetching = fetchProfile(through: server.session())
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(59))
        let endedEarly = endings.wasCalled
        await clock.advance(by: .seconds(1))
        await fetching.value

        #expect(!endedEarly)
        let timedOut: [URLError.Code?] = [.timedOut]
        #expect(endings.calls == timedOut)
    }

    @Test("A timeout longer than a hundred years means none, so the answer comes however late")
    func timeoutTooLongMeansNone() async throws {
        profileRoute.willReturn(.status(200).delayed(by: .seconds(2e12)))

        let fetching = fetchProfile(through: server.session(), timeout: 1e12)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(2e12))
        await fetching.value

        let answered: [URLError.Code?] = [nil]
        #expect(endings.calls == answered)
    }

    @Test("A timeout of exactly a hundred years still fails the request once the clock reaches it")
    func longestTimeoutTimesOut() async throws {
        let hundredYears: TimeInterval = 100 * 365 * 24 * 60 * 60
        profileRoute.willReturn(.status(200).delayed(by: .seconds(2 * hundredYears)))

        let fetching = fetchProfile(through: server.session(), timeout: hundredYears)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(hundredYears))
        _ = await endings.nextCall(within: requestWindow)

        let timedOut: [URLError.Code?] = [.timedOut]
        #expect(endings.calls == timedOut)
    }

    @Test("A timeout of zero means none, so the answer comes however late")
    func timeoutOfZeroMeansNone() async throws {
        profileRoute.willReturn(.status(200).delayed(by: .seconds(90)))

        let fetching = fetchProfile(through: server.session(), timeout: 0)
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await profileRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(90))
        await fetching.value

        let answered: [URLError.Code?] = [nil]
        #expect(endings.calls == answered)
    }

    /// Fetches the profile through `session`, with its own `timeout` if one is given, and records
    /// how the request ended in ``endings``.
    private func fetchProfile(through session: URLSession, timeout: TimeInterval? = nil) -> Task<Void, Never> {
        Task { [endings] in
            endings(await fetchError("https://api.example.com/me", through: session, timeout: timeout)?.code)
        }
    }

    /// A session of the server's whose configuration times requests out after `seconds`.
    private func session(withTimeout seconds: TimeInterval) -> URLSession {
        let configuration = server.configuration()
        configuration.timeoutIntervalForRequest = seconds
        return URLSession(configuration: configuration)
    }
}

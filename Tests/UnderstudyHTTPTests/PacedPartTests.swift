//
//  PacedPartTests.swift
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

/// A paced body sends each part once the server's clock passes a wait, and a wait that reaches the
/// request's timeout fails the request as timed out, with no test waiting on real time.
@Suite("Bodies paced on the server's clock")
struct PacedPartTests {
    // How long a request may take to reach its route on a busy runner, in seconds.
    let requestWindow = 10.0

    // Swift Testing makes a new suite instance for each test, so no test shares these with
    // another.
    let clock = TestClock()
    let server: StubServer
    let pricesRoute: StubServer.Route

    // The lines the price route sends: two prices, or only the first.
    let prices = ["10", "12"]
    let firstPrice = ["10"]

    init() {
        server = StubServer(clock: clock)
        pricesRoute = server.route(.get, "/prices")
    }

    @Test("Each paced part reaches a delegate once the clock passes its wait, then the body ends")
    func pacedPartsArriveOnTheClock() async throws {
        pricesRoute.willReturn(.lines(prices).paced(every: .seconds(5)))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try #require(await pricesRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(5))
        let firstStep = await reader.nextStep()
        await clock.advance(by: .seconds(5))
        let secondStep = await reader.nextStep()
        let lastStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
        #expect(secondStep == .piece(Data("12\n".utf8)))
        #expect(lastStep == .end(nil))
    }

    @Test("A part whose wait the clock hasn't passed isn't sent, and cancelling then sends nothing more")
    func partWaitsForTheClock() async throws {
        pricesRoute.willReturn(.lines(prices).paced(every: .seconds(5)))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try #require(await pricesRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(5))
        let firstStep = await reader.nextStep()
        await clock.advance(by: .seconds(4))
        reader.task.cancel()
        let nextStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
        #expect(nextStep == .end(.cancelled))
    }

    @Test("A cancelled request gets no paced part, even when the clock passes the next wait")
    func cancelledRequestGetsNoLaterPart() async throws {
        pricesRoute.willReturn(.lines(prices).paced(every: .seconds(5)))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try #require(await pricesRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(5))
        let firstStep = await reader.nextStep()
        reader.task.cancel()
        await clock.advance(by: .seconds(10))
        let nextStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
        #expect(nextStep == .end(.cancelled))
    }

    @Test("data(for:) gets the paced parts joined once the clock passes every wait")
    func wholeBodyReaderGetsThePartsJoined() async throws {
        pricesRoute.willReturn(.lines(prices).paced(every: .seconds(5)))
        let session = server.session()

        let fetching = Task {
            try await fetch("https://api.example.com/prices", through: session).body
        }
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await pricesRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(5))
        await clock.advance(by: .seconds(5))

        #expect(try await fetching.value == Data("10\n12\n".utf8))
    }

    @Test("A paced body scripted to fail fails with its error after the parts")
    func pacedBodyFailsAfterTheParts() async throws {
        let droppedConnection = URLError(.networkConnectionLost)
        pricesRoute.willReturn(.lines(firstPrice).paced(every: .seconds(5)).failing(with: droppedConnection))
        let session = server.session()

        let fetching = Task {
            await fetchError("https://api.example.com/prices", through: session)
        }
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await pricesRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(5))

        #expect(await fetching.value?.code == .networkConnectionLost)
    }

    @Test("A server clock that fails a wait fails the request with the clock's own error")
    func clockFailureFailsTheRequest() async throws {
        let failingServer = StubServer(clock: FailingClock(failingWithin: .seconds(30)))
        let failingRoute = failingServer.route(.get, "/prices")
        failingRoute.willReturn(.lines(prices).paced(every: .seconds(5)))
        let session = failingServer.session()

        let fetching = Task {
            try await fetch("https://api.example.com/prices", through: session)
        }
        // Cancelled at the end, so a request that never arrives never hangs the test.
        defer {
            fetching.cancel()
        }
        try #require(await failingRoute.nextCall(within: requestWindow) != nil)

        do {
            _ = try await fetching.value
            Issue.record("The request ended without the clock's error")
        } catch {
            // Apple's loader may hand the error on bridged to `NSError`, whose domain names the
            // type.
            #expect(error is ClockFailed || (error as NSError).domain.hasSuffix("ClockFailed"))
        }
    }

    @Test("A wait that reaches the request's timeout fails the request as timed out once the clock reaches the timeout")
    func waitPastTheTimeoutTimesOut() async throws {
        pricesRoute.willReturn(.lines(prices).paced(every: .seconds(45)))
        let session = server.session()
        let endings = Spy<URLError.Code?, Void>()

        let fetching = Task {
            endings(await fetchError("https://api.example.com/prices", through: session, timeout: 30)?.code)
        }
        // Cancelled at the end, so a request that never arrives never waits on the clock.
        defer {
            fetching.cancel()
        }
        try #require(await pricesRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(29))
        let endedEarly = endings.wasCalled
        await clock.advance(by: .seconds(1))
        await fetching.value

        #expect(!endedEarly)
        let timedOut: [URLError.Code?] = [.timedOut]
        #expect(endings.calls == timedOut)
    }

    @Test("A delegate gets the headers, then the timeout, when the first wait reaches it")
    func delegateSeesTheTimeoutAfterTheHeaders() async throws {
        pricesRoute.willReturn(.lines(firstPrice).paced(every: .seconds(60)))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try #require(await pricesRoute.nextCall(within: requestWindow) != nil)
        await clock.advance(by: .seconds(60))
        let firstStep = await reader.nextStep()

        #expect(firstStep == .end(.timedOut))
    }

    @Test("A body the test sends through a stream isn't paced")
    func streamIsNotPaced() async throws {
        let priceStream = StubBodyStream()
        pricesRoute.willReturn(.stream(priceStream).paced(every: .seconds(5)))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try await priceStream.send(line: "10", within: requestWindow)
        let firstStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
    }

    @Test("A paced response keeps its parts, failure and delay, and each of those keeps its pace")
    func pacedResponseKeepsItsParts() {
        let lines = StubResponse.lines(prices)
        let paced = lines.paced(every: .seconds(5))
        let failingThenDelayed = paced.failing(with: URLError(.timedOut)).delayed(by: .seconds(1))

        #expect(paced.parts == lines.parts)
        #expect(paced.headers == lines.headers)
        #expect(paced.pace == .seconds(5))
        #expect(lines.pace == nil)
        #expect(paced != lines)
        #expect(failingThenDelayed.pace == .seconds(5))
        #expect(failingThenDelayed.failure == URLError(.timedOut))
        #expect(failingThenDelayed.delay == .seconds(1))
    }
}

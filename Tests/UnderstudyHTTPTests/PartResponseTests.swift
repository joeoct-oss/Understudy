//
//  PartResponseTests.swift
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

/// A body scripted in parts reaches code that reads it as it arrives in order, and code that reads
/// it whole joined, on every platform; a connection can drop after the parts.
@Suite("Bodies sent in parts")
struct PartResponseTests {
    /// The three parts most tests send.
    static let tickerParts = [Data("first ".utf8), Data("second ".utf8), Data("third".utf8)]

    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server: StubServer

    /// Starts each test with a server of its own.
    init() {
        server = StubServer()
    }

    @Test("Parts reach a data delegate in order, and data(for:) gets them joined")
    func partsArriveInOrder() async throws {
        server.route(.get, "/ticker").willReturn(.parts(Self.tickerParts, status: 206))

        let read = await readParts("https://api.example.com/ticker", from: server)
        let reply = try await fetch("https://api.example.com/ticker", through: server.session())

        #expect(read.error == nil)
        #expect(String(bytes: read.body, encoding: .utf8) == "first second third")
        expectEachPartAlone(read, sent: Self.tickerParts)
        #expect(String(bytes: reply.body, encoding: .utf8) == "first second third")
        #expect(reply.status == 206)
    }

    @Test("A completion handler gets the parts joined")
    func completionHandlerGetsThePartsJoined() async throws {
        server.route(.get, "/ticker").willReturn(.parts(Self.tickerParts))
        let session = server.session()

        let body = await withCheckedContinuation { continuation in
            let task = session.dataTask(with: testURL("https://api.example.com/ticker")) { data, _, _ in
                continuation.resume(returning: data ?? Data())
            }
            task.resume()
        }

        #expect(String(bytes: body, encoding: .utf8) == "first second third")
    }

    @Test("An empty list of parts sends an empty body")
    func emptyPartsSendAnEmptyBody() async throws {
        let noParts: [Data] = []
        server.route(.get, "/ticker").willReturn(.parts(noParts))

        let read = await readParts("https://api.example.com/ticker", from: server)

        #expect(read.error == nil)
        #expect(read.body.isEmpty)
        expectEachPartAlone(read, sent: noParts)
    }

    @Test("Parts carry X-Content-Type-Options: nosniff, unless the test names that header")
    func partsAreNeverSniffed() async throws {
        let ownHeader = ["x-content-type-options": "other"]
        let plainText = ["Content-Type": "text/plain"]
        let ticker = StubResponse.parts(Self.tickerParts, headers: plainText)

        let expectedHeaders = ["Content-Type": "text/plain", "X-Content-Type-Options": "nosniff"]
        #expect(ticker.headers == expectedHeaders)
        #expect(StubResponse.parts(Self.tickerParts, headers: ownHeader).headers == ownHeader)
    }

    @Test("A response in parts has the parts joined as its body, and compares by its parts")
    func partsJoinIntoTheBody() {
        let ticker = StubResponse.parts(Self.tickerParts)
        let joined = StubResponse.data(Data("first second third".utf8), headers: ticker.headers)

        #expect(ticker.parts == Self.tickerParts)
        #expect(ticker.body == joined.body)
        #expect(ticker != joined)
        let wholeBody = [joined.body]
        #expect(joined.parts == wholeBody)
    }

    @Test("Lines are sent a part each, each ending in a line break, as plain UTF-8 text")
    func linesAreSentOneByOne() async throws {
        let priceLines = [#"{"price": 10}"#, #"{"price": 12}"#]
        let prices = StubResponse.lines(priceLines)
        server.route(.get, "/prices").willReturn(prices)

        let read = await readParts("https://api.example.com/prices", from: server)

        let expectedParts = [Data("{\"price\": 10}\n".utf8), Data("{\"price\": 12}\n".utf8)]
        #expect(prices.parts == expectedParts)
        #expect(String(bytes: read.body, encoding: .utf8) == "{\"price\": 10}\n{\"price\": 12}\n")
        expectEachPartAlone(read, sent: prices.parts)
        #expect(read.headers["Content-Type"] == "text/plain; charset=utf-8")
        #expect(read.headers["X-Content-Type-Options"] == "nosniff")
    }

    @Test("Lines keep a Content-Type the test names")
    func linesKeepTheTestsContentType() {
        let emptyObject = ["{}"]
        let ndjson = ["content-type": "application/x-ndjson"]
        let jsonLines = StubResponse.lines(emptyObject, headers: ndjson)

        let expectedHeaders = ["content-type": "application/x-ndjson", "X-Content-Type-Options": "nosniff"]
        #expect(jsonLines.headers == expectedHeaders)
    }

    #if !canImport(FoundationNetworking)
        @Test("Lines read back one by one through bytes(for:), on Apple platforms")
        func linesAreReadOneByOne() async throws {
            let prices = ["10", "12", "15"]
            server.route(.get, "/prices").willReturn(.lines(prices))

            let (bytes, _) = try await server.session().bytes(from: testURL("https://api.example.com/prices"))
            // `var` because each line is added as it is read.
            var readLines: [String] = []
            for try await line in bytes.lines {
                readLines.append(line)
            }

            #expect(readLines == prices)
        }
    #endif

    @Test("Server-sent events are framed as data lines ended by a blank line")
    func serverSentEventsAreFramed() async throws {
        let events = ["first", "two\nlines", "", "windows\r\nlines", "old mac\rlines"]
        server.route(.get, "/events").willReturn(.serverSentEvents(events))

        let read = await readParts("https://api.example.com/events", from: server)

        let expectedBody = """
            data: first\n\ndata: two\ndata: lines\n\ndata: \n\n\
            data: windows\ndata: lines\n\ndata: old mac\ndata: lines\n\n
            """
        #expect(String(bytes: read.body, encoding: .utf8) == expectedBody)
        expectEachPartAlone(read, sent: StubResponse.serverSentEvents(events).parts)
        #expect(read.headers["Content-Type"] == "text/event-stream")
        #expect(read.headers["X-Content-Type-Options"] == "nosniff")
    }

    @Test("Server-sent events keep a Content-Type the test names")
    func serverSentEventsKeepTheTestsContentType() {
        let oneEvent = ["first"]
        let utf8EventStream = ["Content-Type": "text/event-stream; charset=utf-8"]
        let events = StubResponse.serverSentEvents(oneEvent, headers: utf8EventStream)

        let expectedParts = [Data("data: first\n\n".utf8)]
        #expect(events.headers["Content-Type"] == "text/event-stream; charset=utf-8")
        #expect(events.parts == expectedParts)
    }

    @Test("A failure after the parts fails the read, after the parts on Linux")
    func failAfterPartsFailsTheRead() async throws {
        let dropped = StubResponse.parts(Self.tickerParts).failing(with: URLError(.networkConnectionLost))
        server.route(.get, "/ticker").willReturn(dropped)

        let read = await readParts("https://api.example.com/ticker", from: server)
        let fetchFailure = await fetchError("https://api.example.com/ticker", through: server.session())

        // Apple's loading system can drop parts sent right before a failure, so only Linux pins
        // them here.
        expectEachPartAlone(read, sent: Self.tickerParts)
        #expect(read.error?.code == .networkConnectionLost)
        #expect(fetchFailure?.code == .networkConnectionLost)
        #expect(dropped.failure == URLError(.networkConnectionLost))
        #expect(dropped != .parts(Self.tickerParts))
    }

    @Test("A delay keeps the parts and the failure")
    func delayKeepsThePartsAndTheFailure() {
        let oneLine = ["10"]
        let dropped = StubResponse.lines(oneLine).failing(with: URLError(.timedOut))

        let delayed = dropped.delayed(by: .seconds(1))

        #expect(delayed.parts == dropped.parts)
        #expect(delayed.failure == URLError(.timedOut))
        #expect(delayed.headers == dropped.headers)
        #expect(delayed.delay == .seconds(1))
    }

    @Test("A response in parts is recorded and counted like any other")
    func partsAreRecordedLikeAnyRequest() async throws {
        let tickerRoute = server.route(.get, "/ticker")
        tickerRoute.willReturn(.parts(Self.tickerParts))

        _ = try await fetch("https://api.example.com/ticker?symbol=AAPL", through: server.session())
        _ = await readParts("https://api.example.com/ticker?symbol=MSFT", from: server)

        #expect(tickerRoute.callCount == 2)
        #expect(tickerRoute.lastCall?.url.query == "symbol=MSFT")
    }

    /// Checks that a data delegate got each of the `sent` parts in a call of its own, on Linux,
    /// where each part the stub sends is one call. Apple's loading system may join parts sent back
    /// to back, so there only the joined body, which each test checks, is pinned.
    private func expectEachPartAlone(
        _ read: ReadParts,
        sent: [Data],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #if canImport(FoundationNetworking)
            #expect(read.pieces == sent, sourceLocation: sourceLocation)
        #endif
    }
}

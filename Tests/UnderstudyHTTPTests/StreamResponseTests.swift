//
//  StreamResponseTests.swift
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

/// A body the test sends part by part reaches code that reads it as it arrives, one part before the
/// next, and code that reads it whole once it ends; the test can end it, fail it, and see the code
/// under test cancel it.
@Suite("Bodies the test sends part by part")
struct StreamResponseTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    let server: StubServer

    /// The stream most tests answer with.
    let priceStream: StubBodyStream

    /// Starts each test with a server and a price stream of its own.
    init() {
        server = StubServer()
        priceStream = StubBodyStream()
    }

    @Test("A sent part reaches a data delegate before the next part is sent")
    func pushedPartReachesTheReaderBeforeTheNext() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try await priceStream.send(line: "10", within: requestWindow)
        let firstStep = await reader.nextStep()
        try await priceStream.send(line: "12", within: requestWindow)
        let secondStep = await reader.nextStep()
        priceStream.finish()
        let lastStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
        #expect(secondStep == .piece(Data("12\n".utf8)))
        #expect(lastStep == .end(nil))
    }

    @Test("finish() ends the body, and data(for:) gets every part joined")
    func finishEndsTheBody() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream, status: 206))
        let session = server.session()

        let fetching = Task {
            try await fetch("https://api.example.com/prices", through: session)
        }
        try await priceStream.send(Data("first ".utf8), within: requestWindow)
        try await priceStream.send(Data("second".utf8), within: requestWindow)
        priceStream.finish()
        let reply = try await fetching.value

        #expect(String(bytes: reply.body, encoding: .utf8) == "first second")
        #expect(reply.status == 206)
        #expect(reply.headers["X-Content-Type-Options"] == "nosniff")
    }

    @Test("finish() before the request comes ends an empty body once it does")
    func finishWithNoPartsEndsAnEmptyBody() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))

        priceStream.finish()
        let reply = try await fetch("https://api.example.com/prices", through: server.session())

        #expect(reply.body.isEmpty)
    }

    #if !canImport(FoundationNetworking)
        @Test("Sent lines read back one by one through bytes(for:), on Apple platforms")
        func linesAreReadOneByOneThroughBytes() async throws {
            server.route(.get, "/prices").willReturn(.stream(priceStream))
            let (bytes, _) = try await server.session().bytes(from: testURL("https://api.example.com/prices"))
            // `var` because reading moves it on.
            var lines = bytes.lines.makeAsyncIterator()

            try await priceStream.send(line: "10", within: requestWindow)
            let firstLine = try await lines.next()
            try await priceStream.send(line: "12", within: requestWindow)
            let secondLine = try await lines.next()
            priceStream.finish()
            let afterEnd = try await lines.next()

            #expect(firstLine == "10")
            #expect(secondLine == "12")
            #expect(afterEnd == nil)
        }
    #endif

    @Test("fail(with:) after two parts gives a delegate both parts, then the error")
    func failAfterPartsFailsTheRead() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try await priceStream.send(line: "10", within: requestWindow)
        let firstStep = await reader.nextStep()
        try await priceStream.send(line: "12", within: requestWindow)
        let secondStep = await reader.nextStep()
        priceStream.fail(with: URLError(.networkConnectionLost))
        let lastStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
        #expect(secondStep == .piece(Data("12\n".utf8)))
        #expect(lastStep == .end(.networkConnectionLost))
    }

    @Test("fail(with:) fails data(for:) with the error")
    func failFailsAWholeBodyRead() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))
        let session = server.session()

        let fetching = Task {
            await fetchError("https://api.example.com/prices", through: session)
        }
        try await priceStream.send(line: "10", within: requestWindow)
        priceStream.fail(with: URLError(.networkConnectionLost))
        let failure = await fetching.value

        #expect(failure?.code == .networkConnectionLost)
    }

    @Test("A stream scripted with failing(with:) fails once the test calls finish()")
    func scriptedFailureEndsTheStream() async throws {
        let dropped = StubResponse.stream(priceStream).failing(with: URLError(.timedOut))
        server.route(.get, "/prices").willReturn(dropped)
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try await priceStream.send(line: "10", within: requestWindow)
        let firstStep = await reader.nextStep()
        priceStream.finish()
        let lastStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
        #expect(lastStep == .end(.timedOut))
    }

    @Test("Cancelling the reader's task stops the stream: a later send throws CancellationError")
    func cancelledTaskStopsTheStream() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try await priceStream.send(line: "10", within: requestWindow)
        _ = await reader.nextStep()
        reader.task.cancel()
        let lastStep = await reader.nextStep()

        #expect(lastStep == .end(.cancelled))
        await #expect(throws: CancellationError.self) {
            try await priceStream.send(line: "12")
        }
        priceStream.finish()
        await #expect(throws: CancellationError.self) {
            try await priceStream.send(line: "15")
        }
    }

    @Test("Cancelling a whole-body read stops the stream: a later send throws CancellationError")
    func cancelledWholeBodyReadStopsTheStream() async throws {
        let pricesRoute = server.route(.get, "/prices")
        pricesRoute.willReturn(.stream(priceStream))
        let session = server.session()

        let fetching = Task {
            await fetchError("https://api.example.com/prices", through: session)
        }
        try await priceStream.send(line: "10", within: requestWindow)
        fetching.cancel()
        let failure = await fetching.value

        #expect(failure?.code == .cancelled)
        #expect(pricesRoute.callCount == 1)
        await #expect(throws: CancellationError.self) {
            try await priceStream.send(line: "12")
        }
    }

    @Test("A part no request takes in time throws StubPartNotSent, and is never sent")
    func partNoRequestTakesIsNotSent() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))

        let shortWindow = 0.05
        await #expect(throws: StubPartNotSent.notTaken(within: shortWindow)) {
            try await priceStream.send(line: "10", within: shortWindow)
        }
        let reader = LiveReader("https://api.example.com/prices", from: server)
        try await priceStream.send(line: "12", within: requestWindow)
        let firstStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("12\n".utf8)))
    }

    @Test("A part sent after the body ended throws StubPartNotSent")
    func partAfterTheEndIsNotSent() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        priceStream.finish()
        priceStream.fail(with: URLError(.networkConnectionLost))
        let lastStep = await reader.nextStep()

        #expect(lastStep == .end(nil))
        // `var` because the send below sets it.
        var sendError: (any Error)?
        do {
            try await priceStream.send(line: "10")
        } catch {
            sendError = error
        }
        let notSent = try #require(sendError as? StubPartNotSent)
        #expect(notSent == .afterEnd)
    }

    @Test("StubPartNotSent says in words why the part wasn't sent")
    func partNotSentReadsWhy() {
        let afterEnd = StubPartNotSent.afterEnd
        let notTaken = StubPartNotSent.notTaken(within: 2)

        #expect(afterEnd.description == "The part was sent after the stream's body ended.")
        #expect(notTaken.description == "No request read the part within 2.0 seconds.")
    }

    @Test("A send with a nan wait fails at once instead of waiting forever")
    func nanWaitFailsAtOnce() async {
        await #expect(throws: StubPartNotSent.self) {
            try await priceStream.send(line: "10", within: .nan)
        }
    }

    @Test("An empty part reaches no reader, and the part after it does")
    func emptyPartReachesNoReader() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))
        let reader = LiveReader("https://api.example.com/prices", from: server)

        try await priceStream.send(Data(), within: requestWindow)
        try await priceStream.send(line: "10", within: requestWindow)
        let firstStep = await reader.nextStep()

        #expect(firstStep == .piece(Data("10\n".utf8)))
    }

    @Test("Cancelling a request while its delayed stream answer waits stops the stream")
    func cancelDuringTheDelayStopsTheStream() async {
        let clock = TestClock()
        let clockedServer = StubServer(clock: clock)
        let pricesRoute = clockedServer.route(.get, "/prices")
        pricesRoute.willReturn(.stream(priceStream).delayed(by: .seconds(30)))
        let session = clockedServer.session()

        let fetching = Task {
            await fetchError("https://api.example.com/prices", through: session)
        }
        _ = await pricesRoute.nextCall(within: requestWindow)
        // Lets the answer reach its delay, so the cancel lands while it waits.
        await clock.advance()
        fetching.cancel()
        let failure = await fetching.value

        #expect(failure?.code == .cancelled)
        await #expect(throws: CancellationError.self) {
            try await priceStream.send(line: "10")
        }
    }

    @Test("Cancelling a request whose route is held stops the stream the test then resumes it with")
    func heldAnswerAfterACancelStopsTheStream() async {
        let held = server.route(.get, "/prices").holdNextCall()
        let session = server.session()

        let fetching = Task {
            await fetchError("https://api.example.com/prices", through: session)
        }
        _ = await held.arrived(within: requestWindow)
        fetching.cancel()
        let failure = await fetching.value
        held.resume(returning: .stream(priceStream))

        #expect(failure?.code == .cancelled)
        await #expect(throws: CancellationError.self) {
            try await priceStream.send(line: "10")
        }
    }

    @Test("Cancelling another request answered with the same stream leaves the first one reading")
    func cancellingAnotherRequestKeepsTheStream() async throws {
        let pricesRoute = server.route(.get, "/prices")
        pricesRoute.willReturn(.stream(priceStream))
        let reader = LiveReader("https://api.example.com/prices", from: server)
        try await priceStream.send(line: "10", within: requestWindow)
        let firstStep = await reader.nextStep()
        let held = pricesRoute.holdNextCall()
        let session = server.session()

        let fetching = Task {
            await fetchError("https://api.example.com/prices", through: session)
        }
        _ = await held.arrived(within: requestWindow)
        fetching.cancel()
        let failure = await fetching.value
        held.resume(returning: .stream(priceStream))
        try await priceStream.send(line: "12", within: requestWindow)
        let secondStep = await reader.nextStep()
        try await priceStream.send(line: "15", within: requestWindow)
        let laterSteps = [secondStep, await reader.nextStep()]

        let expected: [ReadStep?] = [.piece(Data("12\n".utf8)), .piece(Data("15\n".utf8))]
        #expect(firstStep == .piece(Data("10\n".utf8)))
        #expect(failure?.code == .cancelled)
        #expect(laterSteps == expected)
    }

    @Test("Parts sent at the same time before the request comes all reach it")
    func partsSentAtTheSameTimeAllReachTheRequest() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))

        async let firstSend: Void = priceStream.send(line: "10", within: requestWindow)
        async let secondSend: Void = priceStream.send(line: "12", within: requestWindow)
        // Runs out of time, which lets the two sends above start before the request comes.
        await #expect(throws: StubPartNotSent.self) {
            try await priceStream.send(line: "late", within: 0.05)
        }
        let reader = LiveReader("https://api.example.com/prices", from: server)
        _ = try await (firstSend, secondSend)
        priceStream.finish()
        // `var` because each step adds to it: a session may hand over two parts as one piece.
        var body = Data()
        while case .piece(let piece) = await reader.nextStep() {
            body += piece
        }

        // The two sends race, so either part may come first.
        let expected = ["10\n12\n", "12\n10\n"].map { text in Data(text.utf8) }
        #expect(expected.contains(body))
    }

    @Test("A stream is let go once its body ended, while its session goes on", .timeLimit(.minutes(1)))
    func endedStreamIsLetGo() async throws {
        let session = server.session()
        // `var` because the stream goes away: held weakly, it lives on only if the stub keeps it.
        weak var endedStream: StubBodyStream?
        endedStream = try await streamThatEnded(through: session)

        // The stub lets go on queues of its own, a moment after the reader has the body. The time
        // limit stops a stream that is never let go.
        while endedStream != nil, !Task.isCancelled {
            await Task.yield()
        }

        #expect(endedStream == nil)
        session.invalidateAndCancel()
    }

    @Test("A second request answered with the same stream fails with resourceUnavailable")
    func secondRequestFails() async throws {
        server.route(.get, "/prices").willReturn(.stream(priceStream))
        let reader = LiveReader("https://api.example.com/prices", from: server)
        try await priceStream.send(line: "10", within: requestWindow)
        _ = await reader.nextStep()

        let failure = await fetchError("https://api.example.com/prices", through: server.session())
        try await priceStream.send(line: "12", within: requestWindow)
        let secondStep = await reader.nextStep()

        #expect(failure?.code == .resourceUnavailable)
        #expect(secondStep == .piece(Data("12\n".utf8)))
    }

    @Test("A stream response carries nosniff, has no parts, and compares by its stream")
    func streamResponsesCompareByStream() {
        let ownHeader = ["X-Content-Type-Options": "other"]
        let noSniffHeader = ["X-Content-Type-Options": "nosniff"]
        let answer = StubResponse.stream(priceStream)

        #expect(answer.headers == noSniffHeader)
        #expect(StubResponse.stream(priceStream, headers: ownHeader).headers == ownHeader)
        #expect(answer.parts.isEmpty)
        #expect(answer.body.isEmpty)
        #expect(answer == .stream(priceStream))
        #expect(answer != .stream(StubBodyStream()))
        #expect(answer.failing(with: URLError(.timedOut)).delayed(by: .seconds(1)).stream == priceStream)
    }

    @Test("A stream response is recorded and counted like any other")
    func streamIsRecordedLikeAnyRequest() async throws {
        let pricesRoute = server.route(.get, "/prices")
        pricesRoute.willReturn(.stream(priceStream))

        let reader = LiveReader("https://api.example.com/prices?symbol=AAPL", from: server)
        priceStream.finish()
        _ = await reader.nextStep()

        #expect(pricesRoute.callCount == 1)
        #expect(pricesRoute.lastCall?.url.query == "symbol=AAPL")
    }

    /// A stream that answered a request of `session`, ended, and is no longer in its route.
    private func streamThatEnded(through session: URLSession) async throws -> StubBodyStream {
        let stream = StubBodyStream()
        let pricesRoute = server.route(.get, "/prices")
        pricesRoute.willReturn(.stream(stream))
        stream.finish()

        _ = try await fetch("https://api.example.com/prices", through: session)

        pricesRoute.willReturn(.status(200))
        return stream
    }
}

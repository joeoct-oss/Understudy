//
//  TestABodyThatArrivesInPartsGuide.swift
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

/// The guide's price ticker: it publishes each price as its line arrives, until the connection
/// ends.
///
/// Conformances:
/// - `URLSessionDataDelegate`, so the session hands it each part of the body as it comes.
/// - `@unchecked Sendable`, as the session calls it on its own queue: `lock` guards
///   `unfinishedLine`, and the stream and its continuation are `Sendable`.
private final class PriceTicker: NSObject, URLSessionDataDelegate,
    @unchecked Sendable
{
    let prices: AsyncThrowingStream<Int, any Error>
    private let newPrice: AsyncThrowingStream<Int, any Error>.Continuation
    private let lock: NSLock
    // `var` because each part adds to it, and a finished line leaves it.
    private var unfinishedLine: Data

    override init() {
        lock = NSLock()
        unfinishedLine = Data()
        (prices, newPrice) = AsyncThrowingStream.makeStream()
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive data: Data
    ) {
        for price in finishedPrices(adding: data) {
            newPrice.yield(price)
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: (any Error)?
    ) {
        newPrice.finish(throwing: error)
    }

    // A part can end in the middle of a line, so the rest of that
    // line waits here for the next part.
    private func finishedPrices(adding part: Data) -> [Int] {
        lock.lock()
        defer {
            lock.unlock()
        }
        unfinishedLine.append(part)
        let newline = UInt8(ascii: "\n")
        let lines = unfinishedLine.split(
            separator: newline,
            omittingEmptySubsequences: false
        )
        unfinishedLine = Data(lines.last ?? Data())
        return lines.dropLast().compactMap { line in
            String(bytes: line, encoding: .utf8).flatMap(Int.init)
        }
    }
}

/// The examples of the "Test a body that arrives in parts" guide, as the guide shows them.
@Suite("Guide: test a body that arrives in parts")
struct TestABodyThatArrivesInPartsGuide {
    let server: StubServer

    init() {
        server = StubServer()
    }

    @Test("Shows each price as it arrives, then the lost connection", .timeLimit(.minutes(1)))
    func showsEachPriceAsItArrives() async throws {
        let pricesAddress = testURL("https://api.example.com/prices")
        let priceStream = StubBodyStream()
        server.route(.get, "/prices")
            .willReturn(.stream(priceStream))
        let ticker = PriceTicker()
        let session = URLSession(
            configuration: server.configuration(),
            delegate: ticker,
            delegateQueue: nil
        )
        defer {
            session.invalidateAndCancel()
        }
        session.dataTask(with: pricesAddress).resume()
        // `var` because reading moves it on.
        var prices = ticker.prices.makeAsyncIterator()

        try await priceStream.send(line: "10", within: 10)
        #expect(try await prices.next() == 10)

        try await priceStream.send(Data("1".utf8), within: 10)
        try await priceStream.send(line: "2", within: 10)
        #expect(try await prices.next() == 12)

        priceStream.fail(with: URLError(.networkConnectionLost))
        // `var` because the catch sets it.
        var lostConnection: URLError?
        do {
            _ = try await prices.next()
        } catch {
            lostConnection = error as? URLError
        }
        #expect(lostConnection?.code == .networkConnectionLost)
    }

    @Test("Events scripted up front reach code that reads the whole body")
    func readsScriptedLines() async throws {
        let priceLines = ["10", "12"]
        server.route(.get, "/prices")
            .willReturn(.lines(priceLines))

        let reply = try await fetch("https://api.example.com/prices", through: server.session())

        #expect(reply.body == Data("10\n12\n".utf8))
    }

    @Test("A part waits on the server's clock", .timeLimit(.minutes(1)))
    func pacesItsParts() async throws {
        let priceLines = ["10", "12"]
        let clock = TestClock()
        let server = StubServer(clock: clock)
        let pricesRoute = server.route(.get, "/prices")
        pricesRoute.willReturn(
            .lines(priceLines).paced(every: .seconds(30))
        )

        let session = server.session()
        async let reply = fetch("https://api.example.com/prices", through: session, timeout: 300)
        try #require(await pricesRoute.nextCall(within: 10) != nil)
        try #require(await clock.waitForSleep(endingWithin: .seconds(30), within: 10))
        await clock.advance(by: .seconds(30))
        try #require(await clock.waitForSleep(endingWithin: .seconds(30), within: 10))
        await clock.advance(by: .seconds(30))

        #expect(try await reply.body == Data("10\n12\n".utf8))
    }
}

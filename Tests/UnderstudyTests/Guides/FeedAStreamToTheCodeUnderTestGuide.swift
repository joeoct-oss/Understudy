//
//  FeedAStreamToTheCodeUnderTestGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Feed a stream to the code under test" guide, as the guide shows them.
@Suite("Guide: feed a stream to the code under test", .timeLimit(.minutes(1)))
@MainActor
struct FeedAStreamToTheCodeUnderTestGuide {
    @Test("The ticker shows each price as it comes")
    func tickerShowsEachNewPrice() async throws {
        let service = PriceServiceSpy()
        let ticker = PriceTicker(service: service)
        let watching = Task { await ticker.watchPrices(of: "ACME") }

        let symbol = await service.pricesSpy.nextCall()
        let feed = try #require(service.pricesFeeds.last)
        feed.yield(10)
        feed.yield(11)
        feed.finish()
        await watching.value

        let expected = [10, 11]
        #expect(symbol == "ACME")
        #expect(ticker.shown == expected)
    }

    @Test("The ticker is live while it listens, until the stream ends")
    func tickerIsLiveWhileItListens() async throws {
        let service = PriceServiceSpy()
        let ticker = PriceTicker(service: service)
        let watching = Task { await ticker.watchPrices(of: "ACME") }
        _ = await service.pricesSpy.nextCall()
        let feed = try #require(service.pricesFeeds.last)

        try await feed.untilListening()
        #expect(ticker.isLive)

        feed.finish()
        await watching.value
        #expect(!ticker.isLive)
    }

    @Test("The ticker says trades are offline when their stream fails")
    func tickerSaysTradesAreOffline() async throws {
        let service = PriceServiceSpy()
        let ticker = PriceTicker(service: service)
        let watching = Task { await ticker.watchTrades() }
        _ = await service.tradesSpy.nextCall()

        let feed = try #require(service.tradesFeeds.last)
        feed.yield(5)
        feed.finish(throwing: PriceError.offline)
        await watching.value

        let expected = [5]
        #expect(ticker.shown == expected)
        #expect(ticker.message == "Trades are offline")
    }

    @Test("A stream passed to the double's initializer is what its calls get")
    func ownStreamStillWins() async {
        let feed = StreamFeed<Int>()
        let service = PriceServiceSpy(prices: feed.stream)
        let ticker = PriceTicker(service: service)
        feed.yield(12)
        feed.finish()

        await ticker.watchPrices(of: "ACME")

        let expected = [12]
        #expect(ticker.shown == expected)
        #expect(service.pricesFeeds.all.isEmpty)
    }
}

/// Why the price service can't answer.
private enum PriceError: Error {
    case offline
}

/// Prices and trades as they happen.
///
/// Requirements:
/// - `Sendable`, because the ticker reads its streams from tasks of its own.
@GenerateSpies
private protocol PriceService: Sendable {
    func prices(for symbol: String) -> AsyncStream<Int>
    func trades() -> AsyncThrowingStream<Int, any Error>
}

/// A ticker that shows each price as it comes, and says when it is live.
@MainActor
private final class PriceTicker {
    // `var` because each price is added as it comes.
    private(set) var shown: [Int]
    // `var` because it is live only while it reads.
    private(set) var isLive: Bool
    // `var` because a failed stream sets it.
    private(set) var message: String?
    private let service: any PriceService

    init(service: any PriceService) {
        shown = []
        isLive = false
        self.service = service
    }

    func watchPrices(of symbol: String) async {
        isLive = true
        for await price in service.prices(for: symbol) {
            shown.append(price)
        }
        isLive = false
    }

    func watchTrades() async {
        do {
            for try await trade in service.trades() {
                shown.append(trade)
            }
        } catch {
            message = "Trades are offline"
        }
    }
}

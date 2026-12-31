//
//  StreamFeedBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Testing
import Understudy

/// What feeding a stream costs, from a requirement that returns one to the code that reads it.
@Suite("Stream feeds", .serialized)
struct StreamFeedBenchmarks {
    /// The values each stream gives.
    private static let values = 100

    /// The streams each run reads.
    private static let streams = 100

    /// Times feeding a stream its values and reading them all, per value.
    @Test("Feeding and reading a stream of 100 values")
    func feedingAndReading() async throws {
        let name = "Feeding a stream 100 values and reading them, per value"
        try await Measure.time("Spies", name, count: Self.streams * Self.values, unit: "ns") {
            let double = TickerSpy()
            for _ in 0..<Self.streams {
                let prices = double.prices()
                let feed = try #require(double.pricesFeeds.last)
                for price in 0..<Self.values {
                    feed.yield(price)
                }
                feed.finish()
                for await price in prices {
                    _ = price
                }
            }
        }
    }
}

/// Prices that arrive one by one.
@GenerateSpies
private protocol Ticker {
    func prices() -> AsyncStream<Int>
}

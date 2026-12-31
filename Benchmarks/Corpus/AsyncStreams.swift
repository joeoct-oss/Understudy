//
//  AsyncStreams.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// Requirements that return a stream the test feeds.
@GenerateSpies
protocol Ticker {
    func prices(for symbol: String) -> AsyncStream<Int>
    func trades() async throws -> AsyncThrowingStream<Int, any Error>
}

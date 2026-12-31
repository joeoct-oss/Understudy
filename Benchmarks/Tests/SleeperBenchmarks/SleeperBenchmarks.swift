//
//  SleeperBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Testing
import Understudy

/// What moving a `TestClock` costs when most of the tasks that sleep on it aren't due.
@Suite("Sleepers not due", .serialized)
struct SleeperBenchmarks {
    /// The tasks whose sleep ends long after the test.
    private static let waiting = 1_000

    /// The advances each run makes, each of which wakes one task.
    private static let advances = 10

    /// Times an advance that wakes one task, which then sleeps again, while 1,000 others sleep on.
    @Test("Advancing past one sleep while 1,000 others aren't due")
    func advancingPastOneOfMany() async throws {
        let clock = TestClock()
        try await withThrowingTaskGroup(of: Void.self) { group in
            // Each sleep ends before the ones that started earlier, so the wait below is for it.
            for sleeper in 0..<Self.waiting {
                let span = Duration.seconds(1_000_000 - sleeper)
                group.addTask {
                    try? await clock.sleep(for: span)
                }
                try #require(await clock.waitForSleep(endingWithin: span))
            }
            group.addTask {
                while !Task.isCancelled {
                    try? await clock.sleep(for: .seconds(1))
                }
            }
            try #require(await clock.waitForSleep(endingWithin: .seconds(1)))
            let name = "`advance` that wakes 1 task while 1,000 others aren't due"
            await Measure.time("Test clock", name, count: Self.advances, unit: "ms") {
                for _ in 0..<Self.advances {
                    await clock.advance(by: .seconds(1))
                }
            }
            group.cancelAll()
        }
    }
}

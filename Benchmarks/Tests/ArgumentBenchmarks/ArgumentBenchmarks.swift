//
//  ArgumentBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Testing
import Understudy

/// What a call costs on a spy that looks at the call: one with answers by argument, one with an
/// expected number of calls, and one that answers with a closure, plain or async.
@Suite("Answers by argument", .serialized)
struct ArgumentBenchmarks {
    /// The calls each run makes.
    private static let calls = 10_000

    /// The answers by argument the spy holds.
    private static let answers = 10

    /// The checks each run makes of a long record.
    private static let checks = 100

    /// Times a call that the first of ten answers by argument fits, and one only the last fits.
    @Test("A call on a spy with ten answers by argument", arguments: [0, answers - 1])
    func callWithAnswersByArgument(_ fitting: Int) async {
        let place = fitting == 0 ? "first" : "last"
        let spy = Spy<Int, Int>(returning: 0)
        for answer in 0..<Self.answers {
            spy.willReturn(answer, when: { input in input == answer })
        }
        let name = "A call on `Spy` with 10 answers by argument, the \(place) set fits"
        await Measure.time("Spies", name, count: Self.calls, unit: "ns") {
            spy.reset()
            for _ in 0..<Self.calls {
                _ = spy(fitting)
            }
        }
    }

    /// Times checking an expected range of calls on a record of 10,000.
    @Test("Checking an expected range of calls on a spy with 10,000 calls")
    func expectedRangeOnALongRecord() async {
        let spy = Spy<Int, Int>(returning: 0)
        for call in 0..<Self.calls {
            _ = spy(call)
        }
        spy.expect(times: 1..., where: { input in input >= 0 })
        let name = "`verify()` with an expected range of calls, on a spy with 10,000 calls"
        await Measure.time("Spies", name, count: Self.checks, unit: "µs") {
            for _ in 0..<Self.checks {
                _ = spy.verify()
            }
        }
    }

    /// Times an awaited call that a plain closure answers.
    @Test("An awaited call answered by a plain closure")
    func callAnsweredByAPlainClosure() async {
        await Measure.time("Spies", "An awaited call answered by a plain closure", count: Self.calls, unit: "ns") {
            let spy = Spy<Int, Int>(answering: { input in input + 1 })
            for call in 0..<Self.calls {
                _ = await spy.respond(to: call)
            }
        }
    }

    /// Times an awaited call that an async closure answers.
    @Test("An awaited call answered by an async closure")
    func callAnsweredByAnAsyncClosure() async {
        await Measure.time("Spies", "An awaited call answered by an async closure", count: Self.calls, unit: "ns") {
            let spy = Spy<Int, Int>(returning: 0)
            spy.willAnswer { input async in input + 1 }
            for call in 0..<Self.calls {
                _ = await spy.respond(to: call)
            }
        }
    }
}

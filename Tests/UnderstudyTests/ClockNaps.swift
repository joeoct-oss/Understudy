//
//  ClockNaps.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

func nap(on clock: TestClock, for delay: Duration, logging name: String, to log: Spy<String, Void>)
    async throws
{
    try await clock.sleep(for: delay)
    log(name)
}

/// Sleeps until 10, then until 30, logging each wake.
func napTwice(on clock: TestClock, log: Spy<String, Void>) async throws {
    try await nap(on: clock, for: .seconds(10), logging: "first, at 10", to: log)
    try await nap(on: clock, for: .seconds(20), logging: "first, at 30", to: log)
}

func napThenReadTheTime(on clock: TestClock, for delay: Duration, to wokeAt: Spy<TestClock.Instant, Void>)
    async throws
{
    try await clock.sleep(for: delay)
    wokeAt(clock.now)
}

func napInALoop(on clock: TestClock, times: Int, to log: Spy<String, Void>) async throws {
    for round in 1...times {
        try await nap(on: clock, for: .seconds(1), logging: "round \(round)", to: log)
    }
}

@MainActor
func napOnTheMainActor(on clock: TestClock, to log: Spy<String, Void>) async throws {
    try await clock.sleep(for: .seconds(1))
    MainActor.assertIsolated()
    log("main actor")
}

/// Sleeps a second, then waits behind `gate`, which the test opens only after its advance has
/// returned, then sleeps another second.
func napPastTheAdvance(
    on clock: TestClock,
    behind gate: Spy<Int, Void>,
    to wokeAt: Spy<TestClock.Instant, Void>
) async throws {
    try await napThenReadTheTime(on: clock, for: .seconds(1), to: wokeAt)
    await gate.respond(to: 1)
    try await napThenReadTheTime(on: clock, for: .seconds(1), to: wokeAt)
}

/// Sleeps a second, waits behind `gate`, which the test opens only after two advances have
/// returned, then reads the time without sleeping again.
func napWaitThenReadTheTime(
    on clock: TestClock,
    behind gate: Spy<Int, Void>,
    to readAt: Spy<TestClock.Instant, Void>
) async throws {
    try await clock.sleep(for: .seconds(1))
    await gate.respond(to: 1)
    readAt(clock.now)
}

/// Sleeps until 3, then until 2, which has passed, reading the time after each.
func napUntilThreeThenTwo(on clock: TestClock, to wokeAt: Spy<TestClock.Instant, Void>) async throws {
    try await clock.sleep(until: TestClock.Instant(offset: .seconds(3)))
    wokeAt(clock.now)
    try await clock.sleep(until: TestClock.Instant(offset: .seconds(2)))
    wokeAt(clock.now)
}

/// Sleeps one second, waits at the gate while the test advances, then advances by one second.
func napThenAdvance(on clock: TestClock, behind gate: Spy<Int, Void>) async throws {
    try await clock.sleep(for: .seconds(1))
    await gate.respond(to: 1)
    await clock.advance(by: .seconds(1))
}

/// Sleeps until 1, then signals the listener, which the clock never woke.
func napThenSignal(on clock: TestClock, with signal: AsyncStream<Void>.Continuation) async throws {
    try await clock.sleep(for: .seconds(1))
    signal.yield()
    signal.finish()
}

/// Waits for the signal, then sleeps two seconds on the clock.
func napOnSignal(
    on clock: TestClock,
    from signals: AsyncStream<Void>,
    to wokeAt: Spy<TestClock.Instant, Void>
) async throws {
    for await _ in signals {
        try await napThenReadTheTime(on: clock, for: .seconds(2), to: wokeAt)
    }
}

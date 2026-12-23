//
//  TestClockTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// `TestClock` moves only when the test moves it, and wakes what waits on it in deadline order.
///
/// Every test has a time limit, so a sleep the clock fails to wake fails the run instead of
/// stalling it. The sleeping work runs in `async let` children, which the limit cancels.
@Suite("Test clock")
struct TestClockTests {
    // The environment variable that says how many times the actor-hop test runs.
    private static let hopRunsVariable = "UNDERSTUDY_CLOCK_HOP_RUNS"

    // How many times the actor-hop test runs, one after another, so the runs measure the clock
    // rather than many tests competing for threads. The Stress workflow and the macOS checks ask
    // for 1,000, the release gate for `advance`; any other run hops enough to show the path works.
    private static let hopRuns = max(askedHopRuns ?? 20, 1)

    // The count the environment asks for, or `nil` when it asks for none. A count that isn't a
    // whole number reads as zero, so the hop test fails on it in place of passing with too few
    // runs.
    private static let askedHopRuns = ProcessInfo.processInfo.environment[hopRunsVariable].map { asked in
        Int(asked) ?? 0
    }

    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    let clock = TestClock()
    let log = Spy<String, Void>()

    @Test("A sleep wakes only when the clock reaches its deadline", .timeLimit(.minutes(1)))
    func sleeperWakesOnlyAtItsDeadline() async throws {
        async let napped: Void = nap(on: clock, for: .seconds(5), logging: "woke", to: log)
        await clock.advance(by: .seconds(4))
        let wokeEarly = log.wasCalled
        await clock.advance(by: .seconds(1))
        try await napped

        let expected = ["woke"]
        #expect(!wokeEarly)
        #expect(log.calls == expected)
        #expect(clock.now == TestClock.Instant(offset: .seconds(5)))
    }

    @Test(
        "Sleeps wake in deadline order in one advance, a sleep that follows a sleep included",
        .timeLimit(.minutes(1))
    )
    func sleepersWakeInDeadlineOrder() async throws {
        async let first: Void = napTwice(on: clock, log: log)
        async let second: Void = nap(on: clock, for: .seconds(20), logging: "second", to: log)
        await clock.advance(by: .seconds(30))
        try await first
        try await second

        let expected = ["first, at 10", "second", "first, at 30"]
        #expect(log.calls == expected)
    }

    @Test("A sleep until a deadline the clock has reached returns without an advance", .timeLimit(.minutes(1)))
    func sleepAlreadyDueReturnsAtOnce() async throws {
        await clock.advance(by: .seconds(5))

        try await clock.sleep(until: clock.now)
        try await clock.sleep(until: TestClock.Instant(offset: .seconds(3)))

        #expect(clock.now == TestClock.Instant(offset: .seconds(5)))
    }

    @Test(
        "A woken sleep reads its own deadline as the clock's time, not the end of the advance",
        .timeLimit(.minutes(1))
    )
    func nowIsTheDeadlineOfEachWokenSleeper() async throws {
        let wokeAt = Spy<TestClock.Instant, Void>()
        async let early: Void = napThenReadTheTime(on: clock, for: .seconds(2), to: wokeAt)
        async let late: Void = napThenReadTheTime(on: clock, for: .seconds(7), to: wokeAt)
        await clock.advance(by: .seconds(10))
        try await early
        try await late

        let expected = [TestClock.Instant(offset: .seconds(2)), TestClock.Instant(offset: .seconds(7))]
        #expect(wokeAt.calls == expected)
        #expect(clock.now == TestClock.Instant(offset: .seconds(10)))
    }

    @Test(
        "A cancelled sleep throws CancellationError, whether it was cancelled before or while it waited",
        .timeLimit(.minutes(1))
    )
    func cancelledSleeperThrowsCancellation() async {
        let waiting = Task {
            try await clock.sleep(for: .seconds(1))
        }
        await clock.advance()
        waiting.cancel()
        let cancelledFirst = Task {
            withUnsafeCurrentTask { task in
                task?.cancel()
            }
            try await clock.sleep(for: .seconds(1))
        }

        await #expect(throws: CancellationError.self) {
            try await waiting.value
        }
        await #expect(throws: CancellationError.self) {
            try await cancelledFirst.value
        }
    }

    @Test("Sleeps with the same deadline wake in the order they started", .timeLimit(.minutes(1)))
    func sleepsWithTheSameDeadlineWakeInTheOrderTheyStarted() async throws {
        let first = Task {
            try await nap(on: clock, for: .seconds(5), logging: "first", to: log)
        }
        await clock.advance()
        let second = Task {
            try await nap(on: clock, for: .seconds(5), logging: "second", to: log)
        }
        await clock.advance()
        await clock.advance(by: .seconds(5))
        try await first.value
        try await second.value

        let expected = ["first", "second"]
        #expect(log.calls == expected)
    }

    @Test("Cancelling one sleep leaves the others asleep until their deadline", .timeLimit(.minutes(1)))
    func cancellingOneSleepLeavesTheOthersAsleep() async throws {
        let cancelled = Task {
            try await nap(on: clock, for: .seconds(5), logging: "cancelled", to: log)
        }
        let kept = Task {
            try await nap(on: clock, for: .seconds(5), logging: "kept", to: log)
        }
        await clock.advance()
        cancelled.cancel()
        let keptWokeEarly = log.wasCalled
        await clock.advance(by: .seconds(5))

        let expected = ["kept"]
        await #expect(throws: CancellationError.self) {
            try await cancelled.value
        }
        await #expect(throws: Never.self) {
            try await kept.value
        }
        #expect(!keptWokeEarly)
        #expect(log.calls == expected)
    }

    @Test("Running the clock finishes every sleep, and leaves it at the last deadline", .timeLimit(.minutes(1)))
    func runFinishesEveryWaitingSleep() async throws {
        async let looped: Void = napInALoop(on: clock, times: 5, to: log)
        await clock.run()
        try await looped

        #expect(log.callCount == 5)
        #expect(clock.now == TestClock.Instant(offset: .seconds(5)))
    }

    @Test("Main-actor code that sleeps on the clock wakes inside the advance", .timeLimit(.minutes(1)))
    func mainActorSleeperWakes() async throws {
        async let napped: Void = napOnTheMainActor(on: clock, to: log)
        await clock.advance(by: .seconds(1))
        try await napped

        let expected = ["main actor"]
        #expect(log.calls == expected)
    }

    @Test("The test clock goes where code asks for any clock, in place of the real one", .timeLimit(.minutes(1)))
    func clockIsUsableAsAnyClock() async throws {
        let reminder = Reminder(clock: clock)

        async let message = reminder.remind(after: .seconds(60))
        await clock.advance(by: .seconds(60))

        #expect(try await message == Reminder.message)
    }

    @Test(
        "Woken work that hops across actors and the main actor between sleeps wakes at each deadline",
        .serialized,
        .timeLimit(.minutes(1)),
        arguments: 0..<hopRuns
    )
    func wokenWorkThatHopsAcrossActorsSettles(_ run: Int) async throws {
        let wokeAt = Spy<TestClock.Instant, Void>()
        let askedOrDefaultRuns = Self.askedHopRuns ?? Self.hopRuns
        try #require(askedOrDefaultRuns > 0, "\(Self.hopRunsVariable) must be a whole number above zero")

        async let hopped: Void = napAndHop(on: clock, times: 3, to: wokeAt)
        await clock.advance(by: .seconds(3))
        try await hopped

        let expected = (1...3).map { seconds in TestClock.Instant(offset: .seconds(seconds)) }
        #expect(wokeAt.calls == expected)
    }

    @Test(
        "A woken task that sleeps again only after the advance returned still counts from when it woke",
        .timeLimit(.minutes(1))
    )
    func lateSleepCountsFromTheWakeDeadline() async throws {
        let gate = Spy<Int, Void>()
        let wokeAt = Spy<TestClock.Instant, Void>()
        let held = gate.holdNextCall()

        async let napped: Void = napPastTheAdvance(on: clock, behind: gate, to: wokeAt)
        await clock.advance(by: .seconds(5))
        _ = await held.arrived(within: callWindow)
        held.resume(returning: ())
        try await napped

        let expected = [TestClock.Instant(offset: .seconds(1)), TestClock.Instant(offset: .seconds(2))]
        #expect(wokeAt.calls == expected)
        #expect(clock.now == TestClock.Instant(offset: .seconds(5)))
    }

    @Test(
        "A woken task that hasn't slept again reads the clock's time once the next advance has ended",
        .timeLimit(.minutes(1))
    )
    func wokenTimeLastsOnlyUntilTheNextAdvanceEnds() async throws {
        let gate = Spy<Int, Void>()
        let held = gate.holdNextCall()
        let readAt = Spy<TestClock.Instant, Void>()

        async let napped: Void = napWaitThenReadTheTime(on: clock, behind: gate, to: readAt)
        await clock.advance(by: .seconds(5))
        _ = await held.arrived(within: callWindow)
        await clock.advance(by: .seconds(5))
        held.resume(returning: ())
        try await napped

        let expected = [TestClock.Instant(offset: .seconds(10))]
        #expect(readAt.calls == expected)
    }

    @Test("A woken task's time never goes back when it sleeps until an instant already passed", .timeLimit(.minutes(1)))
    func wokenTaskTimeNeverGoesBack() async throws {
        let wokeAt = Spy<TestClock.Instant, Void>()
        async let napped: Void = napUntilThreeThenTwo(on: clock, to: wokeAt)
        await clock.advance(by: .seconds(5))
        try await napped

        let three = TestClock.Instant(offset: .seconds(3))
        let expected = [three, three]
        #expect(wokeAt.calls == expected)
    }

    @Test(
        "Advancing by a duration from a task the clock woke moves on from the clock's time",
        .timeLimit(.minutes(1))
    )
    func advanceByFromAWokenTaskStartsAtTheClocksTime() async throws {
        let gate = Spy<Int, Void>()
        let held = gate.holdNextCall()

        async let napped: Void = napThenAdvance(on: clock, behind: gate)
        await clock.advance(by: .seconds(5))
        _ = await held.arrived(within: callWindow)
        held.resume(returning: ())
        try await napped

        #expect(clock.now == TestClock.Instant(offset: .seconds(6)))
    }

    @Test(
        "A sleep that another task starts during an advance is woken when its deadline falls inside it",
        .timeLimit(.minutes(1))
    )
    func sleepStartedDuringAdvanceIsWoken() async throws {
        let wokeAt = Spy<TestClock.Instant, Void>()
        let (signals, signal) = AsyncStream.makeStream(of: Void.self)

        async let listened: Void = napOnSignal(on: clock, from: signals, to: wokeAt)
        async let signalled: Void = napThenSignal(on: clock, with: signal)
        await clock.advance(by: .seconds(5))
        let wokenInsideTheAdvance = wokeAt.calls
        try await signalled
        try await listened

        let expected = [TestClock.Instant(offset: .seconds(3))]
        #expect(wokenInsideTheAdvance == expected)
    }

    @Test("Advancing to an instant in the past leaves the clock where it is", .timeLimit(.minutes(1)))
    func advanceToThePastDoesNothing() async {
        await clock.advance(by: .seconds(5))

        await clock.advance(to: TestClock.Instant(offset: .seconds(2)))

        #expect(clock.now == TestClock.Instant(offset: .seconds(5)))
    }

    @Test("The clock moves by exactly what the test asks for, and instants measure it", .timeLimit(.minutes(1)))
    func clockMovesByExactlyWhatTheTestAsks() async {
        let start = clock.now

        await clock.advance(by: .nanoseconds(1))

        #expect(clock.minimumResolution == .zero)
        #expect(start.duration(to: clock.now) == .nanoseconds(1))
        #expect(start.advanced(by: .nanoseconds(1)) == clock.now)
    }

    @Test("waitForSleep returns once a sleep due within the span waits", .timeLimit(.minutes(1)))
    func waitForSleepSeesALateSleep() async throws {
        let wokeAt = Spy<TestClock.Instant, Void>()
        await clock.advance(by: .seconds(10))
        let (signals, signal) = AsyncStream.makeStream(of: Void.self)
        async let napped: Void = napOnSignal(on: clock, from: signals, to: wokeAt)
        // Nothing sleeps until the signal, so the wait below starts before the sleep does.
        let sleptBeforeSignal = await clock.waitForSleep(endingWithin: .seconds(2), within: 0)
        async let started = clock.waitForSleep(endingWithin: .seconds(2), within: 10)

        signal.yield()
        signal.finish()
        let sleepStarted = await started
        await clock.advance(by: .seconds(2))
        try await napped

        let expected = [TestClock.Instant(offset: .seconds(12))]
        #expect(!sleptBeforeSignal)
        #expect(sleepStarted)
        #expect(wokeAt.calls == expected)
    }

    @Test("waitForSleep returns at once for a sleep that already waits", .timeLimit(.minutes(1)))
    func waitForSleepSeesAWaitingSleep() async throws {
        async let napped: Void = nap(on: clock, for: .seconds(1), logging: "woke", to: log)
        await clock.advance()

        let started = await clock.waitForSleep(endingWithin: .seconds(1), within: 0)
        await clock.advance(by: .seconds(1))
        try await napped

        #expect(started)
    }

    @Test("waitForSleep gives false to a cancelled task, even with a sleep in the span", .timeLimit(.minutes(1)))
    func waitForSleepGivesFalseWhenCancelled() async throws {
        async let napped: Void = nap(on: clock, for: .seconds(1), logging: "woke", to: log)
        await clock.advance()

        let waiter = Task { [clock] in
            withUnsafeCurrentTask { currentTask in currentTask?.cancel() }
            return await clock.waitForSleep(endingWithin: .seconds(1))
        }
        let started = await waiter.value
        await clock.advance(by: .seconds(1))
        try await napped

        #expect(!started)
    }

    @Test("waitForSleep gives false when only a later sleep waits", .timeLimit(.minutes(1)))
    func waitForSleepIgnoresALaterSleep() async throws {
        async let napped: Void = nap(on: clock, for: .seconds(45), logging: "woke", to: log)
        try #require(await clock.waitForSleep(endingWithin: .seconds(45), within: 10))

        // A short real-time limit, so the wait runs out of time.
        let started = await clock.waitForSleep(endingWithin: .seconds(2), within: 0.05)
        await clock.advance(by: .seconds(45))
        try await napped

        #expect(!started)
    }
}

/// The code under test in the tests above: it waits on whatever clock it is given.
private struct Reminder {
    static let message = "Time's up"

    let clock: any Clock<Duration>

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    func remind(after delay: Duration) async throws -> String {
        try await clock.sleep(for: delay)
        return Self.message
    }
}

/// Hands out a value, so woken work has an actor to hop to.
private actor Inbox {
    func take() -> String {
        "letter"
    }
}

/// Keeps what it is given, so woken work has a second actor to hop to.
private actor Outbox {
    func send(_ letter: String) -> String {
        letter
    }
}

private func nap(on clock: TestClock, for delay: Duration, logging name: String, to log: Spy<String, Void>)
    async throws
{
    try await clock.sleep(for: delay)
    log(name)
}

/// Sleeps until 10, then until 30, logging each wake.
private func napTwice(on clock: TestClock, log: Spy<String, Void>) async throws {
    try await nap(on: clock, for: .seconds(10), logging: "first, at 10", to: log)
    try await nap(on: clock, for: .seconds(20), logging: "first, at 30", to: log)
}

private func napThenReadTheTime(on clock: TestClock, for delay: Duration, to wokeAt: Spy<TestClock.Instant, Void>)
    async throws
{
    try await clock.sleep(for: delay)
    wokeAt(clock.now)
}

private func napInALoop(on clock: TestClock, times: Int, to log: Spy<String, Void>) async throws {
    for round in 1...times {
        try await nap(on: clock, for: .seconds(1), logging: "round \(round)", to: log)
    }
}

@MainActor
private func napOnTheMainActor(on clock: TestClock, to log: Spy<String, Void>) async throws {
    try await clock.sleep(for: .seconds(1))
    MainActor.assertIsolated()
    log("main actor")
}

/// Sleeps a second at a time, and after each wake hops to two actors and the main actor before
/// the next sleep.
private func napAndHop(on clock: TestClock, times: Int, to wokeAt: Spy<TestClock.Instant, Void>) async throws {
    let inbox = Inbox()
    let outbox = Outbox()
    for _ in 1...times {
        try await clock.sleep(for: .seconds(1))
        _ = await outbox.send(await inbox.take())
        await MainActor.run {
            wokeAt(clock.now)
        }
    }
}

/// Sleeps a second, then waits behind `gate`, which the test opens only after its advance has
/// returned, then sleeps another second.
private func napPastTheAdvance(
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
private func napWaitThenReadTheTime(
    on clock: TestClock,
    behind gate: Spy<Int, Void>,
    to readAt: Spy<TestClock.Instant, Void>
) async throws {
    try await clock.sleep(for: .seconds(1))
    await gate.respond(to: 1)
    readAt(clock.now)
}

/// Sleeps until 3, then until 2, which has passed, reading the time after each.
private func napUntilThreeThenTwo(on clock: TestClock, to wokeAt: Spy<TestClock.Instant, Void>) async throws {
    try await clock.sleep(until: TestClock.Instant(offset: .seconds(3)))
    wokeAt(clock.now)
    try await clock.sleep(until: TestClock.Instant(offset: .seconds(2)))
    wokeAt(clock.now)
}

/// Sleeps one second, waits at the gate while the test advances, then advances by one second.
private func napThenAdvance(on clock: TestClock, behind gate: Spy<Int, Void>) async throws {
    try await clock.sleep(for: .seconds(1))
    await gate.respond(to: 1)
    await clock.advance(by: .seconds(1))
}

/// Sleeps until 1, then signals the listener, which the clock never woke.
private func napThenSignal(on clock: TestClock, with signal: AsyncStream<Void>.Continuation) async throws {
    try await clock.sleep(for: .seconds(1))
    signal.yield()
    signal.finish()
}

/// Waits for the signal, then sleeps two seconds on the clock.
private func napOnSignal(
    on clock: TestClock,
    from signals: AsyncStream<Void>,
    to wokeAt: Spy<TestClock.Instant, Void>
) async throws {
    for await _ in signals {
        try await napThenReadTheTime(on: clock, for: .seconds(2), to: wokeAt)
    }
}

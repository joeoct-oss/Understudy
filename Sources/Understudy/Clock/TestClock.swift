//
//  TestClock.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A clock that moves only when the test moves it, so code that waits can be tested without real
/// time passing.
///
/// The code under test takes a clock, with the real one as its default, and the test passes a
/// `TestClock` and moves it:
///
/// ```swift
/// let clock = TestClock()
/// let auth = AuthService(clock: clock)
/// async let account = auth.signIn(email: "ana@example.com", password: "pw")
///
/// await clock.advance(by: .milliseconds(400))
/// #expect(try await account.email == "ana@example.com")
/// ```
///
/// `now` starts at zero, and the clock never goes back. A sleep wakes only when ``advance(by:)``,
/// ``advance(to:)`` or ``run()`` reaches its deadline, and a cancelled sleep throws
/// `CancellationError`, as the system clocks do.
///
/// **What `advance` promises.** It wakes each sleep whose deadline the window reaches, in
/// deadline order, with `now` set to that deadline as it wakes. A woken task reads `now` as
/// the deadline it woke at until it sleeps again, or until the end of the next advance, so its
/// next sleep counts from when it woke.
/// After each wake, `advance` lets the other tasks run until the woken task sleeps on the clock
/// again, even across actors and the main actor, and that sleep is woken in the same call when
/// it falls inside the window. It waits for that for up to 10 ms of real time. Before the first
/// wake it lets work run for 10 ms too, and for up to 100 ms while no sleep waits on the clock,
/// so tasks just started reach their first sleep.
/// Swift has no public way to know when every task has reached its next suspension, so a woken
/// task that takes longer, such as one that waits on real I/O, may still be running when
/// `advance` returns. It never misses its deadlines, though: a sleep it starts later, inside the
/// window the clock has passed, returns at once. A task the clock didn't wake, such as one
/// that sleeps once an error reaches it, counts its sleep from the time it starts it, so the
/// test waits for that sleep with ``waitForSleep(endingWithin:within:)`` before it moves on.
///
/// Conformances:
/// - `Clock`, so it goes wherever the code under test asks for an `any Clock<Duration>`.
/// - `@unchecked Sendable`, which `Clock` needs, so the test and the code under test can share
///   it across tasks and actors: every stored value is read and written only under `lock`.
public final class TestClock: Clock, @unchecked Sendable {
    /// A point in the test clock's time: how far it is from zero.
    ///
    /// Conformances:
    /// - `InstantProtocol`, which `Clock` needs for its instants: instants compare, hash and
    ///   move by a `Duration`.
    public struct Instant: InstantProtocol {
        /// How far this instant is from the clock's zero.
        public let offset: Duration

        /// Creates the instant `offset` from the clock's zero.
        public init(offset: Duration) {
            self.offset = offset
        }

        /// Whether `lhs` comes before `rhs`.
        public static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.offset < rhs.offset
        }

        /// The instant `duration` after this one.
        public func advanced(by duration: Duration) -> Self {
            Self(offset: offset + duration)
        }

        /// How long it is from this instant to `other`.
        public func duration(to other: Self) -> Duration {
            other.offset - offset
        }
    }

    /// A sleep that waits for the clock: when it wakes, the task that sleeps, and the
    /// continuation that resumes it.
    private struct Sleeper {
        /// Tells this sleep apart from the others, so cancellation finds it.
        let id: Int
        /// When the sleep wakes.
        let deadline: Instant
        /// The sleeping task's identity, so ``settle(after:)`` sees when it sleeps again.
        let task: Int?
        /// Resumes the sleeping task, or throws in it when the sleep is cancelled.
        let continuation: CheckedContinuation<Void, any Error>
    }

    /// A ``waitForSleep(endingWithin:within:)`` wait: the latest deadline it counts, and where it
    /// gets its answer.
    private struct SleepWatcher {
        /// The latest deadline a sleep may have to end the wait.
        let latest: Instant
        /// Ends the wait: `true` once such a sleep waits, `nil` when its time is up first.
        let delivery: Delivery<Bool>
    }

    /// The fewest times ``advance(to:)`` yields after each wake, so woken work runs on to its
    /// next sleep. 64 left a task that hops across actors behind in tests.
    private static let minimumYields = 1_000

    /// How long ``advance(to:)`` keeps yielding after a wake when the woken task doesn't sleep
    /// again, and before its first wake, in real time. 1,000 yields alone, about a millisecond,
    /// left one run in 1,000 behind on a busy two-core machine, where a hop to the main actor
    /// can wait longer than that.
    private static let quietTime = Duration.milliseconds(10)

    /// How long ``advance(to:)`` keeps yielding before its first wake while no sleep waits on the
    /// clock, in real time, so a task started just before it reaches its first sleep. 10 ms left
    /// about one run in 3,000 behind on GitHub's macOS runners, where the task's sleep then
    /// never woke. Any sleep already waiting ends this wait at once.
    private static let firstSleepTime = Duration.milliseconds(100)

    /// Guards every stored value below.
    private let lock: NSLock

    /// The clock's time. `var` because the clock moves; only ``takeSleeper(dueBy:)`` and
    /// ``moveNow(to:)`` move it, and never back.
    private var current: Instant

    /// The sleeps waiting for the clock, in the order they started. `var` because sleeps start
    /// and wake; only ``wait(_:)``, ``takeSleeper(dueBy:)`` and ``cancelSleeper(_:)``
    /// change it.
    private var sleepers: [Sleeper]

    /// The sleeps that have been called but don't wait yet. A sleep cancelled in that moment
    /// leaves it, and throws as soon as it would wait. `var` because sleeps start and get
    /// cancelled; only ``sleep(until:tolerance:)``, ``wait(_:)`` and
    /// ``cancelSleeper(_:)`` change it.
    private var starting: Set<Int>

    /// The time each woken task reads as ``now`` until it sleeps again: the deadline it woke at,
    /// with the number of advances that had finished when it woke. So the task's next sleep
    /// counts from when it woke, even when it gets there after the advance has moved on.
    ///
    /// A task is known by its identity, which a new task can reuse once the old one ends. So an
    /// entry lasts only until the end of the advance after the one that woke the task, and a
    /// task that ends without sleeping again can't lend its time to a later one beyond that.
    /// `var` because tasks wake and sleep; only ``wait(_:)``, ``takeSleeper(dueBy:)`` and
    /// ``forgetOldWakes()`` change it.
    private var wokenAt: [Int: (instant: Instant, advance: Int)]

    /// How many advances, and runs, have finished. `var` because each one adds one; only
    /// ``forgetOldWakes()`` changes it.
    private var finishedAdvances: Int

    /// The id the next sleep gets. `var` because each sleep takes one.
    private var nextSleeperID: Int

    /// The ``waitForSleep(endingWithin:within:)`` waits still watching for a sleep, by id. `var`
    /// because waits start and end; only ``waitForSleep(endingWithin:within:)``,
    /// ``takeDueWatchers()`` and ``stopWatching(_:)`` change it.
    private var sleepWatchers: [Int: SleepWatcher]

    /// The waits a sleep has matched, by id, kept until each wait returns. A sleep matches under
    /// the same lock that it starts waiting in, so the match stands even when the sleep is
    /// cancelled or woken, or the wait runs out of time, before the wait hears of it. `var`
    /// because waits get matched and return; only ``takeDueWatchers()`` and
    /// ``waitForSleep(endingWithin:within:)`` change it.
    private var matchedWatchers: Set<Int>

    /// The id the next ``waitForSleep(endingWithin:within:)`` wait gets. `var` because each wait
    /// takes one.
    private var nextWatcherID: Int

    /// The clock's time, which starts at zero and moves only when the test moves it. A task the
    /// clock woke reads the deadline it woke at, until it sleeps again or the next advance ends.
    public var now: Instant {
        let task = withUnsafeCurrentTask { currentTask in currentTask?.hashValue }
        return synchronized {
            task.flatMap { task in wokenAt[task]?.instant } ?? current
        }
    }

    /// Zero: the clock moves by exactly what the test asks for.
    public var minimumResolution: Duration {
        .zero
    }

    /// Creates a clock at zero, with nothing waiting.
    public init() {
        lock = NSLock()
        current = Instant(offset: .zero)
        sleepers = []
        starting = []
        wokenAt = [:]
        finishedAdvances = 0
        nextSleeperID = 0
        sleepWatchers = [:]
        matchedWatchers = []
        nextWatcherID = 0
    }

    /// Waits until the test moves the clock to `deadline`, or returns at once when it is already
    /// there. `tolerance` is ignored: the clock wakes a sleep exactly at its deadline.
    ///
    /// - Throws: `CancellationError` when the task is cancelled before or while it waits.
    public func sleep(until deadline: Instant, tolerance _: Duration? = nil) async throws {
        let id = synchronized {
            let id = nextSleeperID
            nextSleeperID += 1
            starting.insert(id)
            return id
        }
        let task = withUnsafeCurrentTask { currentTask in currentTask?.hashValue }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                wait(Sleeper(id: id, deadline: deadline, task: task, continuation: continuation))
            }
        } onCancel: {
            cancelSleeper(id)
        }
    }

    /// Moves the clock on by `duration`, waking every sleep it reaches, in deadline order. See
    /// the type's documentation for what it promises about the work each wake starts.
    public func advance(by duration: Duration) async {
        await advance(to: synchronized { current }.advanced(by: duration))
    }

    /// Moves the clock to `deadline`, waking every sleep it reaches, in deadline order, with
    /// ``now`` set to each sleep's deadline as it wakes. An instant before ``now`` moves nothing,
    /// because the clock never goes back.
    public func advance(to deadline: Instant) async {
        await wakeSleepers(dueBy: deadline)
    }

    /// Lets work that is ready run, without moving the clock: a task just started reaches its
    /// first sleep, and a sleep already due wakes.
    public func advance() async {
        await advance(by: .zero)
    }

    /// Moves the clock on until nothing waits for it, waking each sleep at its deadline, so a
    /// loop of sleeps runs to its end. ``now`` is then the last deadline. Code that always
    /// starts another sleep, such as a repeating timer, keeps it running.
    public func run() async {
        await wakeSleepers(dueBy: nil)
    }

    /// Waits, in real time, until code sleeps on the clock with a deadline at most `span` after
    /// ``now``, such as a retry's backoff that starts only once an error reaches it, so the test
    /// moves the clock after the sleep starts, not before.
    ///
    /// ```swift
    /// await clock.advance(by: .seconds(30))
    /// try #require(await clock.waitForSleep(endingWithin: .seconds(2)))
    /// await clock.advance(by: .seconds(2))
    /// ```
    ///
    /// A sleep that ends later than that, such as an answer delayed past a timeout, doesn't count.
    /// Any sleep due within the span ends the wait, whichever task started it, so keep other
    /// sleeps out of that span: one that is already waiting would let the test move the clock
    /// before the sleep it waits for starts.
    ///
    /// - Parameters:
    ///   - span: How far after ``now``, as the calling task reads it, the sleep's deadline may be.
    ///   - seconds: How long to wait in real time, a second unless the test gives more.
    /// - Returns: `true` once such a sleep waits on the clock; `false` when none does within
    ///   `seconds`, or when the task is cancelled first.
    public func waitForSleep(endingWithin span: Duration, within seconds: Double = 1) async -> Bool {
        let latest = now.advanced(by: span)
        let delivery = Delivery<Bool>()
        // Checks the sleeps already waiting; a sleep that starts later matches the wait itself.
        let (watcherID, released) = synchronized {
            let watcherID = nextWatcherID
            nextWatcherID += 1
            sleepWatchers[watcherID] = SleepWatcher(latest: latest, delivery: delivery)
            return (watcherID, takeDueWatchers())
        }
        release(released)
        await withTaskCancellationHandler {
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    _ = await delivery.value()
                }
                group.addTask {
                    try? await Task.sleep(nanoseconds: UInt64(max(seconds, 0) * 1_000_000_000))
                    // Closes the wait to new matches under the lock that matching uses, so a sleep
                    // that starts after the time is up can't count; a match made before then still
                    // does, and delivers its own answer.
                    if self.stopWatching(watcherID) {
                        _ = delivery.deliver(false)
                    }
                }
                await group.next()
                group.cancelAll()
            }
        } onCancel: {
            _ = delivery.deliver(false)
        }
        // The time-out child has stopped the watching by now, so only the match is left.
        let matched = synchronized {
            matchedWatchers.remove(watcherID) != nil
        }
        return !Task.isCancelled && matched
    }

    /// Runs `body` while holding the lock.
    ///
    /// Not `NSLock.withLock`, which Apple platforms have only from iOS 17 and macOS 14.
    private func synchronized<Value>(_ body: () -> Value) -> Value {
        lock.lock()
        defer {
            lock.unlock()
        }
        return body()
    }

    /// Lets ready work run, then wakes each sleep due by `limit`, earliest first, letting the work
    /// each wake starts run before the next; `nil` wakes every sleep, however far off.
    private func wakeSleepers(dueBy limit: Instant?) async {
        await settle(after: nil)
        while let sleeper = takeSleeper(dueBy: limit) {
            sleeper.continuation.resume()
            await settle(after: sleeper)
        }
        forgetOldWakes()
    }

    /// Counts the advance that just finished, and forgets the wakes of the one before it, whose
    /// tasks have had a whole advance to sleep again.
    private func forgetOldWakes() {
        synchronized {
            finishedAdvances += 1
            wokenAt = wokenAt.filter { _, woken in woken.advance >= finishedAdvances - 1 }
        }
    }

    /// Yields to the other tasks, so the work `woken` started runs on to its next suspension:
    /// at least ``minimumYields`` times, then until the woken task sleeps on this clock again,
    /// or until ``quietTime`` has passed. With nothing woken yet, it waits the quiet time, so
    /// tasks just started reach their first sleep, and then up to ``firstSleepTime`` while no
    /// sleep waits at all.
    private func settle(after woken: Sleeper?) async {
        let start = ContinuousClock.now
        for _ in 0..<Self.minimumYields {
            await Task.yield()
        }
        while ContinuousClock.now - start < Self.quietTime, !isSleeping(woken?.task) {
            await Task.yield()
        }
        guard woken == nil else {
            return
        }
        while ContinuousClock.now - start < Self.firstSleepTime, !hasSleepers() {
            await Task.yield()
        }
    }

    /// Whether any sleep waits on this clock.
    private func hasSleepers() -> Bool {
        synchronized {
            !sleepers.isEmpty
        }
    }

    /// Matches each ``waitForSleep(endingWithin:within:)`` wait that a waiting sleep's deadline
    /// falls in, and returns their deliveries for ``release(_:)``. Called under the lock: by each
    /// wait once it starts watching, and by each sleep as it starts waiting, so the wait ends as
    /// the sleep starts, without polling. A task that polls for seconds can hold up the work it
    /// waits for on Apple platforms' small pool of threads.
    private func takeDueWatchers() -> [Delivery<Bool>] {
        let due = sleepWatchers.filter { _, watcher in
            sleepers.contains { sleeper in sleeper.deadline <= watcher.latest }
        }
        for watcherID in due.keys {
            sleepWatchers[watcherID] = nil
            matchedWatchers.insert(watcherID)
        }
        return due.values.map { watcher in watcher.delivery }
    }

    /// Stops wait `watcherID` from watching for sleeps, and says whether it still was: `false`
    /// once a sleep has matched it.
    private func stopWatching(_ watcherID: Int) -> Bool {
        synchronized {
            sleepWatchers.removeValue(forKey: watcherID) != nil
        }
    }

    /// Ends the matched waits whose deliveries ``takeDueWatchers()`` returned. Called outside
    /// the lock, because a delivery resumes the waiting task.
    private func release(_ released: [Delivery<Bool>]) {
        for delivery in released {
            _ = delivery.deliver(true)
        }
    }

    /// Whether `task` waits on this clock; `false` for no task.
    private func isSleeping(_ task: Int?) -> Bool {
        synchronized {
            task != nil && sleepers.contains { sleeper in sleeper.task == task }
        }
    }

    /// Keeps `sleeper` waiting for its deadline, or ends it at once when the clock is already
    /// there or the sleep was cancelled first. A task cancelled before it sleeps lands here
    /// cancelled, because its cancellation handler runs first.
    private func wait(_ sleeper: Sleeper) {
        let (outcome, released): (Result<Void, any Error>?, [Delivery<Bool>]) = synchronized {
            if starting.remove(sleeper.id) == nil {
                return (.failure(CancellationError()), [])
            }
            if sleeper.deadline <= current {
                // A woken task that got here after the advance passed this deadline catches up,
                // but its time never goes back.
                if let task = sleeper.task, let woken = wokenAt[task] {
                    wokenAt[task] = (max(woken.instant, sleeper.deadline), woken.advance)
                }
                return (.success(()), [])
            }
            if let task = sleeper.task {
                wokenAt[task] = nil
            }
            sleepers.append(sleeper)
            return (nil, takeDueWatchers())
        }
        if let outcome {
            sleeper.continuation.resume(with: outcome)
        }
        release(released)
    }

    /// Takes the sleep with the earliest deadline, the first started among equals, and moves the
    /// clock to its deadline. Only deadlines up to `limit` count; `nil` counts every one.
    ///
    /// When none is due, the clock moves to `limit` in the same step, so a sleep that starts
    /// afterwards inside the window finds its deadline reached and returns at once.
    private func takeSleeper(dueBy limit: Instant?) -> Sleeper? {
        synchronized {
            let due = sleepers.indices.filter { index in
                guard let limit else {
                    return true
                }
                return sleepers[index].deadline <= limit
            }
            guard let next = due.min(by: { left, right in sleepers[left].deadline < sleepers[right].deadline }) else {
                if let limit {
                    moveNow(to: limit)
                }
                return nil
            }
            let sleeper = sleepers.remove(at: next)
            moveNow(to: sleeper.deadline)
            if let task = sleeper.task {
                wokenAt[task] = (sleeper.deadline, finishedAdvances)
            }
            return sleeper
        }
    }

    /// Moves the clock to `instant`, unless that would take it back. Called under the lock.
    private func moveNow(to instant: Instant) {
        current = max(current, instant)
    }

    /// Ends sleep `id` with `CancellationError` when it waits, or makes it throw as soon as it
    /// would wait when it doesn't yet. A sleep that already woke is left as it is.
    private func cancelSleeper(_ id: Int) {
        let cancelled: Sleeper? = synchronized {
            starting.remove(id)
            return sleepers.firstIndex { sleeper in sleeper.id == id }.map { index in sleepers.remove(at: index) }
        }
        cancelled?.continuation.resume(throwing: CancellationError())
    }
}

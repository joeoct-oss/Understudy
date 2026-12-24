//
//  FailingClock.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The error a ``FailingClock`` wait throws.
struct ClockFailed: Error { }

/// A custom clock whose short waits fail, as a clock a test brings can: a wait for an instant
/// within ``failingWithin`` of now throws ``ClockFailed`` at once, and a longer one waits on
/// real time, so a request's default timeout never ends a test first.
///
/// Conformances:
/// - `Clock`, so a ``StubServer`` waits on it: it keeps the instants of `ContinuousClock`.
struct FailingClock: Clock {
    /// The longest wait that fails.
    let failingWithin: Duration

    /// The real clock that gives the time and the longer waits.
    private let realClock: ContinuousClock

    var now: ContinuousClock.Instant {
        realClock.now
    }

    var minimumResolution: Duration {
        realClock.minimumResolution
    }

    init(failingWithin: Duration) {
        realClock = ContinuousClock()
        self.failingWithin = failingWithin
    }

    func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
        guard realClock.now.duration(to: deadline) > failingWithin else {
            throw ClockFailed()
        }
        try await realClock.sleep(until: deadline, tolerance: tolerance)
    }
}

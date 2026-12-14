//
//  TimeoutTimer.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A request's timeout on the server's clock: its deadline is fixed when the timer is made, and
/// an answer races it.
///
/// Conformances:
/// - `Sendable`, so the task that answers a request can take it: it holds only a closure that
///   captures a clock and an instant, both `Sendable`.
struct TimeoutTimer: Sendable {
    /// Waits until the deadline, or throws `CancellationError` once its task is cancelled.
    private let waitForDeadline: @Sendable () async throws -> Void

    /// A timer whose deadline is `timeout` after `clock`'s time now.
    init(on clock: any Clock<Duration>, after timeout: Duration) {
        waitForDeadline = deadlineWait(on: clock, after: timeout)
    }

    /// What `answer` gives, unless the deadline comes first: then `URLError(.timedOut)`, and
    /// `answer`'s task is cancelled. A deadline already passed still lets an answer given at once
    /// win only if it is given first.
    func race(_ answer: @escaping @Sendable () async throws -> StubResponse) async throws -> StubResponse {
        try await withThrowingTaskGroup(of: RaceWinner.self) { group in
            group.addTask {
                .answer(try await answer())
            }
            group.addTask { [waitForDeadline] in
                try await waitForDeadline()
                return .deadline
            }
            defer {
                group.cancelAll()
            }
            // The group always holds the two tasks here, so `next()` gives the first to end.
            let winner = try await group.next() ?? .deadline
            switch winner {
            case .answer(let response):
                return response
            case .deadline:
                throw URLError(.timedOut)
            }
        }
    }
}

/// Which side of a ``TimeoutTimer``'s race ended first.
///
/// Conformances:
/// - `Sendable`, so a task in the race gives it back: it holds only a ``StubResponse``.
private enum RaceWinner: Sendable {
    /// The answer, with what it gave.
    case answer(StubResponse)
    /// The deadline.
    case deadline
}

/// A wait on `clock` until `timeout` after its time now. The deadline is read here, in the caller,
/// so the wait counts from when the timer is made, however late its task starts.
private func deadlineWait<RequestClock: Clock<Duration>>(
    on clock: RequestClock,
    after timeout: Duration
) -> @Sendable () async throws -> Void {
    let deadline = clock.now.advanced(by: timeout)
    return {
        try await clock.sleep(until: deadline, tolerance: nil)
    }
}

/// The timeout of `request`, as the server waits for it on its clock: the request's own
/// `timeoutInterval` when it isn't 60 seconds, `URLRequest`'s default, else the session's
/// `timeoutIntervalForRequest`, when `task`'s session can be found, else 60 seconds. A timeout
/// of zero or less, or one too long for a `Duration`, means none.
///
/// The probe for plan 157 found that neither platform copies the configuration's value into the
/// request a `URLProtocol` gets, so the session's own value is read from the task.
func requestTimeout(of request: URLRequest, in task: URLSessionTask?) -> Duration? {
    let ownTimeout = request.timeoutInterval
    let sessionTimeout = task.flatMap(sessionConfiguration(of:))?.timeoutIntervalForRequest
    let seconds = ownTimeout == defaultTimeoutInterval ? sessionTimeout ?? ownTimeout : ownTimeout
    return seconds > 0 && seconds <= longestTimeout ? .seconds(seconds) : nil
}

/// `URLRequest`'s and `URLSessionConfiguration`'s default timeout, in seconds.
private let defaultTimeoutInterval: TimeInterval = 60

/// The longest timeout the server waits for, in seconds: a hundred years. A longer one, such as
/// `.infinity`, means none, and fits no `Duration`.
private let longestTimeout: TimeInterval = 100 * 365 * 24 * 60 * 60

/// The configuration of `task`'s session, or `nil` where it can't be found.
///
/// `URLSessionTask` doesn't make its session public. On Linux, Foundation keeps it in the task's
/// `session` property, which this reads by reflection, as ``StubProtocol`` finds the task's
/// queue. Apple's loading system answers the key-value name `session`, which this reads only once
/// the task says it responds to it. Either gives `nil` if a later Foundation renames it, and the
/// request's own timeout is used.
private func sessionConfiguration(of task: URLSessionTask) -> URLSessionConfiguration? {
    #if canImport(FoundationNetworking)
        return (storedValue(named: "session", in: task) as? URLSession)?.configuration
    #else
        let answersSession = task.responds(to: NSSelectorFromString("session"))
        return answersSession ? (task.value(forKey: "session") as? URLSession)?.configuration : nil
    #endif
}

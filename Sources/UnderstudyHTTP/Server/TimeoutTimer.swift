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

/// An instant on a server's clock, read when it is made, that a task can wait for. Waiting for an
/// instant rather than for a duration counts from the moment it was read, however late the wait
/// starts, so a test that advances its clock right after it sees a call never moves the wait's
/// start along with it.
///
/// Conformances:
/// - `Sendable`, so the tasks that answer a request can share it: it holds a `Sendable` closure
///   over a clock and its instant, and a duration.
struct ServerInstant: Sendable {
    /// Waits until the instant read at the start, advanced by the duration it is given.
    private let waitFromStart: @Sendable (Duration) async throws -> Void

    /// How far this instant is past the one read at the start.
    private let offset: Duration

    /// The time on `clock` now.
    init(nowOn clock: any Clock<Duration>) {
        self.init(waitFromStart: waitFromNow(on: clock), offset: .zero)
    }

    /// The instant `offset` past the one `waitFromStart` counts from.
    private init(waitFromStart: @escaping @Sendable (Duration) async throws -> Void, offset: Duration) {
        self.waitFromStart = waitFromStart
        self.offset = offset
    }

    /// The instant `duration` later.
    func advanced(by duration: Duration) -> Self {
        Self(waitFromStart: waitFromStart, offset: offset + duration)
    }

    /// Waits until the clock reaches this instant, at once if it already has, or throws
    /// `CancellationError` once the task is cancelled.
    func wait() async throws {
        try await waitFromStart(offset)
    }
}

/// A wait on `clock` until a duration after its time now. The time is read here, in the caller,
/// so the wait counts from then, however late it starts.
private func waitFromNow<RequestClock: Clock<Duration>>(
    on clock: RequestClock
) -> @Sendable (Duration) async throws -> Void {
    let start = clock.now
    return { offset in
        try await clock.sleep(until: start.advanced(by: offset), tolerance: nil)
    }
}

/// A request's timeout on the server's clock: an answer races its deadline.
///
/// Conformances:
/// - `Sendable`, so the task that answers a request can take it: it holds only a
///   ``ServerInstant``.
struct TimeoutTimer: Sendable {
    /// When the request times out.
    let deadline: ServerInstant

    /// What `answer` gives, unless the deadline comes first: then `URLError(.timedOut)`, and
    /// `answer`'s task is cancelled. An answer given at the same instant as the deadline may win
    /// or lose. A stream answer that loses, given just as the deadline came, is stopped, so the
    /// test's next send throws `CancellationError` as it does after any cancel.
    func race(_ answer: @escaping @Sendable () async throws -> RouteAnswer) async throws -> RouteAnswer {
        try await withThrowingTaskGroup(of: RaceWinner.self) { group in
            group.addTask {
                RaceWinner(answer: try await answer())
            }
            group.addTask { [deadline] in
                try await deadline.wait()
                return RaceWinner(answer: nil)
            }
            defer {
                group.cancelAll()
            }
            // The group always holds the two tasks here, so `next()` gives the first to end. A
            // cancelled request makes it throw.
            let winner: RaceWinner?
            do {
                winner = try await group.next()
            } catch {
                await stopLateStream(in: &group)
                throw error
            }
            guard let routeAnswer = winner?.answer else {
                await stopLateStream(in: &group)
                throw URLError(.timedOut)
            }
            return routeAnswer
        }
    }
}

/// Cancels the side of a race still running and stops the stream of an answer it gives anyway,
/// as it can when it was given at the very instant the race ended, so a stream the request never
/// reads is stopped as after any cancel.
private func stopLateStream(in group: inout ThrowingTaskGroup<RaceWinner, any Error>) async {
    group.cancelAll()
    let lateWinner = try? await group.next()
    lateWinner?.answer?.response.stream?.stop(readBy: nil)
}

/// Which side of a ``TimeoutTimer``'s race ended first: the answer, with what it gave, or the
/// deadline, with no response.
///
/// Conformances:
/// - `Sendable`, so a task in the race gives it back: it holds only a ``RouteAnswer``.
private struct RaceWinner: Sendable {
    /// What the answer gave, or `nil` when the deadline ended first.
    let answer: RouteAnswer?
}

/// The timeout of `request`, as the server waits for it on its clock: the request's own
/// `timeoutInterval` when it isn't 60 seconds, `URLRequest`'s default, else the session's
/// `sessionTimeout`, its session's `timeoutIntervalForRequest`, when the session can be found,
/// else 60 seconds. A timeout
/// of zero or less, or one too long for a `Duration`, means none.
///
/// The probe for plan 157 found that neither platform copies the configuration's value into the
/// request a `URLProtocol` gets, so the session's own value is read from the task, by
/// ``sessionTimeout(of:)``.
func requestTimeout(of request: URLRequest, sessionTimeout: TimeInterval?) -> Duration? {
    let ownTimeout = request.timeoutInterval
    let seconds = ownTimeout == defaultTimeoutInterval ? sessionTimeout ?? ownTimeout : ownTimeout
    return seconds > 0 && seconds <= longestTimeout ? .seconds(seconds) : nil
}

/// The timeout `task`'s session gives its requests, in seconds, or `nil` where the session
/// can't be found.
func sessionTimeout(of task: URLSessionTask?) -> TimeInterval? {
    task.flatMap(sessionConfiguration(of:))?.timeoutIntervalForRequest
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

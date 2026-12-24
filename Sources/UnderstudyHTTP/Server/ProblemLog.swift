//
//  ProblemLog.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing

/// What went wrong in a ``StubServer``'s requests and where each problem is reported, oldest
/// first. It is kept apart from the server so that a route's answer still running after its
/// request was cancelled can add a problem without keeping the server alive. The server closes
/// it when it goes away, and from then on each new problem is reported at once.
///
/// Conformances:
/// - `@unchecked Sendable`, so the tasks that answer requests can reach it from any thread: every
///   stored value is read and written under `lock`.
final class ProblemLog: @unchecked Sendable {
    /// Guards every stored value below.
    private let lock: NSLock

    /// The problems not reported yet and where each is reported. `var` because
    /// ``record(_:at:)`` adds each one and a report takes them all, so a route's answer still
    /// running keeps no problem that was already reported.
    private var problems: [(message: String, site: SourceLocation)]

    /// Whether the server is gone, so no later ``report()`` would come. `var` because
    /// ``close()`` sets it.
    private var isClosed: Bool

    /// Creates an open log with no problems in it.
    init() {
        lock = NSLock()
        problems = []
        isClosed = false
    }

    /// Keeps `message`, to report at `problemSite`, or reports it at once if the log is closed.
    func record(_ message: String, at problemSite: SourceLocation) {
        lock.lock()
        problems.append((message, problemSite))
        lock.unlock()
        reportUnreported(evenIfOpen: false)
    }

    /// Reports every problem not reported yet and has each later one reported as it comes, for
    /// a server that is going away while a route's answer may still be running.
    func close() {
        reportUnreported(evenIfOpen: false, closing: true)
    }

    /// Reports, as a Swift Testing issue, every problem not reported yet, each at its own site,
    /// and gives back their messages.
    @discardableResult
    func report() -> [String] {
        reportUnreported(evenIfOpen: true)
    }

    /// Reports every problem not reported yet, each at its own site, and gives back their
    /// messages: always when `evenIfOpen`, otherwise only once the log is closed, so an open log
    /// keeps its problems for the server's next ``report()``. `closing` closes the log in the
    /// same step that takes what is left, so the server's teardown reports those problems itself
    /// and a late answer takes only its own.
    @discardableResult
    private func reportUnreported(evenIfOpen: Bool, closing: Bool = false) -> [String] {
        lock.lock()
        isClosed = isClosed || closing
        let unreported = evenIfOpen || isClosed ? problems : []
        problems.removeFirst(unreported.count)
        lock.unlock()
        for problem in unreported {
            Issue.record(Comment(rawValue: problem.message), sourceLocation: problem.site)
        }
        return unreported.map(\.message)
    }
}

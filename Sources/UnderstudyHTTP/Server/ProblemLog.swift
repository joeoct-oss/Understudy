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
/// request was cancelled can add a problem without keeping the server alive. Whatever is not
/// reported yet when the last holder lets go is reported then.
///
/// Conformances:
/// - `@unchecked Sendable`, so the tasks that answer requests can reach it from any thread: every
///   stored value is read and written under `lock`.
final class ProblemLog: @unchecked Sendable {
    /// Guards every stored value below.
    private let lock = NSLock()

    /// The problems and where each is reported. `var` because ``record(_:at:)`` adds each one.
    private var problems: [(message: String, site: SourceLocation)] = []

    /// How many of ``problems`` have been reported. `var` because each report moves it on.
    private var reportedCount = 0

    /// Reports every problem not reported yet, such as one a route's answer added after its
    /// server went away.
    deinit {
        report()
    }

    /// Keeps `message`, to report at `problemSite`.
    func record(_ message: String, at problemSite: SourceLocation) {
        lock.lock()
        problems.append((message, problemSite))
        lock.unlock()
    }

    /// Reports, as a Swift Testing issue, every problem not reported yet, each at its own site,
    /// and gives back their messages.
    @discardableResult
    func report() -> [String] {
        lock.lock()
        let unreported = problems[reportedCount...]
        reportedCount = problems.count
        lock.unlock()
        for problem in unreported {
            Issue.record(Comment(rawValue: problem.message), sourceLocation: problem.site)
        }
        return unreported.map(\.message)
    }
}

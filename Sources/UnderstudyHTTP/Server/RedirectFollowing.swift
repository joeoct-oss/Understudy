//
//  RedirectFollowing.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The request a session sends next when `response`, a redirect it follows, answers `request`,
/// whose body was `body`; `nil` when `response` isn't one or its `Location` isn't a URL.
///
/// The probe for plan 188 found that Apple's loading system sends exactly the request a
/// `URLProtocol` gives it, so the stub applies the rules a real session applies, Foundation's on
/// Linux: 301 and 302 turn a `POST` into a `GET`, 303 turns any method but `HEAD` into a `GET`,
/// both with no body, and 307 and 308 keep the method and body. The body is the one the stub
/// read, since a body stream can be read once.
func redirectedRequest(for response: StubResponse, after request: URLRequest, body: Data) -> URLRequest? {
    let location = response.followsRedirect ? response.headers["Location"] : nil
    guard let target = location.flatMap({ text in URL(string: text, relativeTo: request.url) }) else {
        return nil
    }
    let method = request.httpMethod ?? "GET"
    let becomesGet = response.status == 303 ? method != "HEAD" : response.status < 303 && method == "POST"
    // `var` because the URL, method and body change after it is copied.
    var next = request
    next.url = target.absoluteURL
    next.httpMethod = becomesGet ? "GET" : method
    next.httpBodyStream = nil
    next.httpBody = becomesGet || body.isEmpty ? nil : body
    return next
}

/// The body `reading` recorded, or none when it failed: a body that can't be read fails the
/// answer, so no redirect reads it.
func recordedBody(of reading: Result<RecordedRequest, any Error>) -> Data {
    reading.map(\.body).flatMapError { _ in Result<Data, Never>.success(Data()) }.get()
}

/// The answer to `request`'s redirect `response`, as a session gives it to the protocol: the 3xx,
/// with the request's URL and the response's headers.
func redirectResponse(_ response: StubResponse, answering request: URLRequest) -> HTTPURLResponse? {
    request.url.flatMap { url in
        HTTPURLResponse(url: url, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: response.headers)
    }
}

#if canImport(FoundationNetworking)
    /// How many redirects in a row Foundation's own loader follows on Linux before it fails the
    /// request with `URLError(.httpTooManyRedirects)`.
    let redirectLimit = 20

    /// Who decides on a redirect for a task on Linux: the task's delegate, asked on its session's
    /// delegate queue, as Foundation's own loader asks it.
    ///
    /// Conformances:
    /// - `@unchecked Sendable`, so the task that answers the request can take it: ``asking``,
    ///   which holds the session, the delegate and the task, none of them `Sendable`, is read and
    ///   written only under `lock`, and the delegate is called only on the session's delegate
    ///   queue, as Foundation calls it. The checked form can't hold them.
    final class RedirectDecider: @unchecked Sendable {
        /// Guards ``asking``.
        private let lock = NSLock()

        /// Whether the task has a delegate, its own or its session's; without one, every
        /// redirect is followed.
        private let hasDelegate: Bool

        /// The delegate with the session it is asked through and the task, or `nil` with no
        /// delegate or where the session can't be found. `var` because a value that isn't
        /// `Sendable` in an `@unchecked Sendable` type is kept under the lock, though it is set
        /// once.
        private var asking: DelegateCall?

        /// Reads `task`'s delegate as Foundation's own loader does, through `task.delegate`, and
        /// its session by reflection. Call it on the task's queue.
        init(for task: URLSessionTask?) {
            let taskDelegate = task?.delegate
            let session = task.flatMap { loadingTask in storedValue(named: "session", in: loadingTask) } as? URLSession
            hasDelegate = taskDelegate != nil
            asking = task.flatMap { loadingTask in
                taskDelegate.flatMap { reader in
                    session.map { taskSession in DelegateCall(session: taskSession, delegate: reader, task: loadingTask)
                    }
                }
            }
        }

        /// The request to send for `redirect`, the answer `response` gives: `next` with no
        /// delegate, the delegate's choice otherwise, or `nil` when it refuses. A delegate this
        /// can't reach, because the session can't be found, refuses, so the stub never follows a
        /// redirect a delegate could have refused.
        func decide(on response: HTTPURLResponse, next: URLRequest) async -> URLRequest? {
            guard let call = delegateCall() else {
                return hasDelegate ? nil : next
            }
            let decided = DecidedRequest()
            return await withCheckedContinuation { continuation in
                call.session.delegateQueue.addOperation {
                    call.delegate.urlSession(
                        call.session,
                        task: call.task,
                        willPerformHTTPRedirection: response,
                        newRequest: next
                    ) { chosen in
                        decided.resume(continuation, with: chosen)
                    }
                }
            }
        }

        /// The delegate to ask, read under `lock`.
        private func delegateCall() -> DelegateCall? {
            lock.lock()
            defer {
                lock.unlock()
            }
            return asking
        }
    }

    /// A delegate, with the session it is asked through and the task it is asked about.
    struct DelegateCall {
        /// The session.
        let session: URLSession

        /// The delegate.
        let delegate: any URLSessionTaskDelegate

        /// The task.
        let task: URLSessionTask
    }

    /// Resumes the task that waits for a delegate's choice once, even if the delegate calls its
    /// completion handler twice.
    ///
    /// Conformances:
    /// - `@unchecked Sendable`, so the delegate's completion handler can take it: ``resumed`` is
    ///   read and written only under `lock`.
    private final class DecidedRequest: @unchecked Sendable {
        /// Guards ``resumed``.
        private let lock = NSLock()

        /// Whether the waiting task was resumed. `var` because the first choice sets it.
        private var resumed = false

        /// Resumes `continuation` with `chosen`, unless it was already resumed.
        func resume(_ continuation: CheckedContinuation<URLRequest?, Never>, with chosen: URLRequest?) {
            lock.lock()
            let first = !resumed
            resumed = true
            lock.unlock()
            _ = first ? continuation.resume(returning: chosen) : ()
        }
    }

#endif

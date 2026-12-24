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
/// read, since a body stream can be read once. A request turned into a `GET` loses the headers
/// that describe its body, while a `GET` that stays one keeps its headers, and a request to
/// another origin, another scheme, host or port, loses its `Authorization` and `Cookie` headers,
/// as the Fetch standard and browsers do, so a route on another host never sees credentials set
/// on the request itself. On Apple platforms the session still adds its own headers to it, an
/// `Authorization` among them included; see ``sessionHeaders(of:)``.
func redirectedRequest(for response: StubResponse, after request: URLRequest, body: Data) -> URLRequest? {
    let location = response.followsRedirect ? response.headers["Location"] : nil
    guard let target = location.flatMap({ text in URL(string: text, relativeTo: request.url) }) else {
        return nil
    }
    let method = request.httpMethod ?? "GET"
    let becomesGet = response.status == 303 ? method != "HEAD" : response.status < 303 && method == "POST"
    let losesBody = becomesGet && method != "GET"
    // `var` because the URL, method and body change after it is copied.
    var next = request
    next.url = target.absoluteURL
    next.httpMethod = becomesGet ? "GET" : method
    next.httpBodyStream = nil
    next.httpBody = becomesGet || body.isEmpty ? nil : body
    let droppedHeaders =
        (losesBody ? bodyHeaderNames : []) + (isSameOrigin(request.url, target) ? [] : credentialHeaderNames)
    for name in droppedHeaders {
        next.setValue(nil, forHTTPHeaderField: name)
    }
    return next
}

/// The headers that describe a request's body, dropped with it.
private let bodyHeaderNames = [
    "Content-Type", "Content-Length", "Content-Encoding", "Content-Language", "Content-Location",
]

/// The headers that carry a request's credentials, dropped on a redirect to another origin.
private let credentialHeaderNames = ["Authorization", "Cookie"]

/// Whether `first` and `second` share a scheme, host and port, each port read from its scheme
/// when the URL names none.
private func isSameOrigin(_ first: URL?, _ second: URL) -> Bool {
    origin(of: first) == origin(of: second.absoluteURL)
}

/// `url`'s scheme, host and port, in lowercase, or `nil` without a URL.
private func origin(of url: URL?) -> String? {
    url.map { address in
        let scheme = address.scheme?.lowercased() ?? ""
        let port = address.port ?? (scheme == "https" ? 443 : 80)
        return "\(scheme)://\(address.host?.lowercased() ?? ""):\(port)"
    }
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

/// The headers `task`'s session adds to each request a redirect sends, its configuration's
/// `httpAdditionalHeaders`, by name, or none where the session can't be found.
///
/// None on Linux, where a stub never sees these headers, on the first request either.
func sessionHeaders(of task: URLSessionTask?) -> [String: String] {
    #if canImport(FoundationNetworking)
        return [:]
    #else
        let headers = task.flatMap(session(of:))?.configuration.httpAdditionalHeaders ?? [:]
        let namedValues = headers.map { name, value in ("\(name)", "\(value)") }
        return Dictionary(namedValues) { first, _ in first }
    #endif
}

extension URLRequest {
    /// The same request with each of `headers` it doesn't have, as Apple's session adds its own
    /// headers to the request a redirect sends, whether the redirect or a delegate made it.
    func adding(_ headers: [String: String]) -> Self {
        let missing = headers.filter { header in value(forHTTPHeaderField: header.key) == nil }
        // `var` because the missing headers are set after it is copied.
        var completed = self
        completed.allHTTPHeaderFields = (allHTTPHeaderFields ?? [:]).merging(missing) { given, _ in given }
        return completed
    }
}

/// How many redirects in a row the stub follows before it fails the request with
/// `URLError(.httpTooManyRedirects)`, as many as Foundation's own loader follows on Linux.
let redirectLimit = 20

/// Who decides on a redirect for a task: the task's delegate or its session's, asked on the
/// session's delegate queue, as Foundation's own loader asks it.
///
/// Conformances:
/// - `@unchecked Sendable`, so the task that answers the request can take it: ``asking``,
///   which holds the session, the delegate and the task, none of them `Sendable`, is read and
///   written only under `lock`, and the delegate is called only on the session's delegate
///   queue, as Foundation calls it. The checked form can't hold them.
final class RedirectDecider: @unchecked Sendable {
    /// Guards ``asking``.
    private let lock: NSLock

    /// Whether the task has a delegate that can refuse a redirect, its own or its session's;
    /// without one, every redirect is followed.
    let hasDelegate: Bool

    /// The delegate with the session it is asked through and the task, or `nil` with no
    /// delegate or where the session can't be found. `var` because a value that isn't
    /// `Sendable` in an `@unchecked Sendable` type is kept under the lock, though it is set
    /// once.
    private var asking: DelegateCall?

    /// Finds the delegate that decides on `task`'s redirects, once for all of them: Apple's
    /// Foundation stops the process when a task's delegate is set after the task started. Call
    /// it on the task's queue.
    init(for task: URLSessionTask?) {
        lock = NSLock()
        let taskSession = task.flatMap(session(of:))
        let taskDelegate = redirectDelegate(of: task, in: taskSession)
        hasDelegate = taskDelegate != nil
        asking = task.flatMap { loadingTask in
            taskDelegate.flatMap { reader in
                taskSession.map { found in DelegateCall(session: found, delegate: reader, task: loadingTask) }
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
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                decided.wait(continuation)
                call.session.delegateQueue.addOperation {
                    _ = decided.isGiven ? () : call.ask(about: response, next: next, then: decided.give)
                }
            }
        } onCancel: {
            decided.give(nil)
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

/// The delegate that decides on the redirects of `task`, which runs in `session`: the task's own,
/// or else the session's; `nil` when neither can refuse one.
///
/// On Linux, `task.delegate` gives the session's delegate when the task has none, and every
/// delegate decides, since the protocol follows the redirect for one that doesn't say. Apple's
/// loading system asks only a delegate that has the method, the task's own first.
private func redirectDelegate(
    of task: URLSessionTask?,
    in session: URLSession?
) -> (any URLSessionTaskDelegate)? {
    #if canImport(FoundationNetworking)
        return task?.delegate
    #else
        let decision = #selector(
            (any URLSessionTaskDelegate).urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)
        )
        let delegates = [task?.delegate, session?.delegate as? any URLSessionTaskDelegate]
        return delegates.compactMap(\.self).first { delegate in delegate.responds(to: decision) }
    #endif
}

/// A delegate, with the session it is asked through and the task it is asked about.
struct DelegateCall {
    /// The session.
    let session: URLSession

    /// The delegate.
    let delegate: any URLSessionTaskDelegate

    /// The task.
    let task: URLSessionTask

    /// Asks ``delegate`` whether ``task`` follows `response` to `next`, handing its choice to
    /// `give`.
    func ask(
        about response: HTTPURLResponse,
        next: URLRequest,
        then give: @escaping @Sendable (URLRequest?) -> Void
    ) {
        #if canImport(FoundationNetworking)
            delegate.urlSession(
                session,
                task: task,
                willPerformHTTPRedirection: response,
                newRequest: next,
                completionHandler: give
            )
        #else
            delegate.urlSession?(
                session,
                task: task,
                willPerformHTTPRedirection: response,
                newRequest: next,
                completionHandler: give
            )
        #endif
    }
}

/// A delegate's choice, given once to the task that waits for it: the first of the delegate's
/// answer and the cancel of the request, even if the delegate answers twice or never.
///
/// Conformances:
/// - `@unchecked Sendable`, so the delegate's completion handler and the cancel handler can
///   take it: ``choice`` and ``waiting`` are read and written only under `lock`.
private final class DecidedRequest: @unchecked Sendable {
    /// Guards ``choice`` and ``waiting``.
    private let lock: NSLock

    /// The choice, once given: `.some(nil)` for a refusal or a cancel. `var` because the
    /// first answer sets it.
    private var choice: URLRequest??

    /// The task waiting for the choice. `var` because ``wait(_:)`` sets it and the resume
    /// takes it.
    private var waiting: CheckedContinuation<URLRequest?, Never>?

    /// Whether a choice was given, so a request cancelled before its delegate is asked never
    /// asks it.
    var isGiven: Bool {
        lock.lock()
        defer {
            lock.unlock()
        }
        return choice != nil
    }

    /// Creates a request with no choice given and no task waiting for one.
    init() {
        lock = NSLock()
    }

    /// Makes `continuation` wait for the choice, or resumes it at once when it was given.
    func wait(_ continuation: CheckedContinuation<URLRequest?, Never>) {
        lock.lock()
        waiting = continuation
        lock.unlock()
        resumeWhenReady()
    }

    /// Gives `chosen`, unless a choice was already given.
    func give(_ chosen: URLRequest?) {
        lock.lock()
        choice = choice ?? .some(chosen)
        lock.unlock()
        resumeWhenReady()
    }

    /// Resumes the waiting task with the choice once both are here, whichever came first.
    /// The task is taken under `lock`, so it is resumed once.
    private func resumeWhenReady() {
        lock.lock()
        let given = choice
        let continuation = given == nil ? nil : waiting
        waiting = given == nil ? waiting : nil
        lock.unlock()
        given.map { chosen in continuation?.resume(returning: chosen) }
    }
}

//
//  RedirectChooser.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// What a ``RedirectChooser`` does with each redirect it is asked about.
enum RedirectChoice {
    /// Follows it as the session proposes.
    case follow
    /// Refuses it, so the 3xx is the answer.
    case refuse
    /// Sends the request to this URL instead.
    case sendTo(URL)
    /// Sends the request with this method instead.
    case sendWithMethod(String)
    /// Sends the request with this timeout, in seconds, instead.
    case sendWithTimeout(TimeInterval)
    /// Holds its answer until the test calls ``RedirectChooser/followHeld()``, as a delegate
    /// that is slow to answer.
    case hold
}

/// A delegate that decides on redirects as a test scripts, and records each one it was asked
/// about, the way code that checks where a redirect goes does.
///
/// `@unchecked Sendable`, as the session calls it on its own queue: ``askedRequests``,
/// ``heldAnswer`` and ``askWaiters`` are read and written only under ``lock``.
final class RedirectChooser: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    /// What it does with each redirect.
    let choice: RedirectChoice

    /// Guards ``askedRequests``, ``heldAnswer`` and ``askWaiters``.
    private let lock: NSLock

    /// The new request of each redirect it was asked about, in order. `var` because each one is
    /// added as it comes.
    private var askedRequests: [URLRequest]

    /// The answer a ``RedirectChoice/hold`` chooser holds: the completion handler and the request
    /// it follows to. `var` because it is set when asked and taken by ``followHeld()``.
    private var heldAnswer: (completion: @Sendable (URLRequest?) -> Void, request: URLRequest)?

    /// The tasks waiting in ``waitUntilAsked()``. `var` because each waiter is added, then all
    /// are taken when it is asked.
    private var askWaiters: [CheckedContinuation<Void, Never>]

    /// The new requests it was asked about so far.
    var asked: [URLRequest] {
        lock.lock()
        defer {
            lock.unlock()
        }
        return askedRequests
    }

    /// A delegate that makes `choice` for every redirect.
    init(_ choice: RedirectChoice) {
        lock = NSLock()
        askedRequests = []
        askWaiters = []
        self.choice = choice
    }

    /// Returns once it has been asked about a redirect.
    func waitUntilAsked() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            let alreadyAsked = !askedRequests.isEmpty
            _ = alreadyAsked ? () : askWaiters.append(continuation)
            lock.unlock()
            _ = alreadyAsked ? continuation.resume() : ()
        }
    }

    /// Holds `completion`, to follow to `request` once the test calls ``followHeld()``.
    private func hold(_ completion: @escaping @Sendable (URLRequest?) -> Void, _ request: URLRequest) {
        lock.lock()
        heldAnswer = (completion, request)
        lock.unlock()
    }

    /// Follows the redirect it holds, if any.
    func followHeld() {
        lock.lock()
        let held = heldAnswer
        heldAnswer = nil
        lock.unlock()
        held.map { answer in answer.completion(answer.request) }
    }

    func urlSession(
        _: URLSession,
        task _: URLSessionTask,
        willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        lock.lock()
        askedRequests.append(request)
        let waiters = askWaiters
        askWaiters.removeAll()
        lock.unlock()
        defer {
            for waiter in waiters {
                waiter.resume()
            }
        }
        switch choice {
        case .follow:
            completionHandler(request)
        case .refuse:
            completionHandler(nil)
        case .sendTo(let url):
            completionHandler(request.sent(to: url))
        case .sendWithMethod(let method):
            completionHandler(request.sent(withMethod: method))
        case .sendWithTimeout(let seconds):
            completionHandler(request.sent(withTimeout: seconds))
        case .hold:
            hold(completionHandler, request)
        }
    }
}

extension URLRequest {
    /// The same request, sent to `url`.
    fileprivate func sent(to url: URL) -> Self {
        // `var` because its URL changes after it is copied.
        var rewritten = self
        rewritten.url = url
        return rewritten
    }

    /// The same request, sent with `method`.
    fileprivate func sent(withMethod method: String) -> Self {
        // `var` because its method changes after it is copied.
        var rewritten = self
        rewritten.httpMethod = method
        return rewritten
    }

    /// The same request, sent with a timeout of `seconds`.
    fileprivate func sent(withTimeout seconds: TimeInterval) -> Self {
        // `var` because its timeout changes after it is copied.
        var rewritten = self
        rewritten.timeoutInterval = seconds
        return rewritten
    }
}

//
//  StubProtocol.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The loading system's side of a ``StubServer``: one instance per request, which records the
/// request and hands it to the server in `Slot`'s slot, then gives the session what the server
/// answered. Each slot's type makes a class of its own, so a session that lists it reaches only
/// that server.
///
/// The answer is worked out in a task, so a test can hold the request, and ``stopLoading()``
/// cancels that task, so cancelling the session's task cancels the stub.
///
/// Not `Sendable`: the loading system makes and calls it. The task it starts reaches it only as a
/// plain `URLProtocol`, to give back the answer, so the task captures no slot type.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
final class StubProtocol<Slot: ServerSlot>: URLProtocol {
    /// Guards ``answering``.
    private let lock = NSLock()

    /// The task that works out the answer, until ``stopLoading()`` cancels it. `var` because
    /// ``startLoading()`` sets it and ``stopLoading()`` takes it.
    private var answering: Task<Void, Never>?

    /// Takes every request: a session that lists this class sends only to this slot's server.
    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    #if !canImport(FoundationNetworking)
    /// The request as it came, since the server matches it as the code under test sent it.
    /// Only Apple's loading system asks for a canonical form, so Linux, whose loading system
    /// never does, builds without it; "A request reaches its route with its URL as sent" in
    /// `PlatformTests` checks it on Apple platforms.
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    #endif

    /// Records the request and starts the task that answers it.
    override func startLoading() {
        let recorded = RecordedRequest(request)
        let slot = Slot.key - 1
        let loading = LoadingRequest(loading: self)
        let task = Task {
            let outcome = await ServerRegistry.shared.answer(recorded, inSlot: slot)
            guard !Task.isCancelled else {
                return
            }
            deliver(outcome, for: recorded.url, through: loading.loading)
        }
        lock.lock()
        answering = task
        lock.unlock()
    }

    /// Cancels the task that answers the request, so a held or delayed answer is never given.
    override func stopLoading() {
        lock.lock()
        let task = answering
        answering = nil
        lock.unlock()
        task?.cancel()
    }
}

/// The protocol instance a request is loading in, handed to the task that answers it.
///
/// Conformances:
/// - `@unchecked Sendable`, so the task can take it. No lock guards it, as it has no state to
///   guard: its one field is a `let`, and the task only gives the instance's client the answer
///   once, which the loading system allows from any thread. `URLProtocol` itself isn't
///   `Sendable` in every SDK this supports, so the checked form doesn't compile.
private struct LoadingRequest: @unchecked Sendable {
    /// The instance.
    let loading: URLProtocol
}

/// Gives `loading`'s session `outcome`: the response and its body, or the error.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
private func deliver(_ outcome: Result<StubResponse, any Error>, for url: URL, through loading: URLProtocol) {
    do {
        let response = try outcome.get()
        let status = response.status
        let headers = response.headers
        if let reply = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) {
            loading.client?.urlProtocol(loading, didReceive: reply, cacheStoragePolicy: .notAllowed)
        }
        loading.client?.urlProtocol(loading, didLoad: response.body)
        loading.client?.urlProtocolDidFinishLoading(loading)
    } catch {
        loading.client?.urlProtocol(loading, didFailWithError: error)
    }
}

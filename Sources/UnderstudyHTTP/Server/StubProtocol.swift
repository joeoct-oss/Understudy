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
/// cancels that task, so cancelling the session's task cancels the stub. Giving the answer and
/// stopping go through one ``DeliveryGate``, so once ``stopLoading()`` returns the session gets no
/// callback for the request.
///
/// Not `Sendable`: the loading system makes and calls it. The task it starts reaches it only as a
/// plain `URLProtocol`, to give back the answer, so the task captures no slot type.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
final class StubProtocol<Slot: ServerSlot>: URLProtocol {
    /// Guards ``answering``.
    private let lock = NSLock()

    /// What the task gives the answer through, and what ``stopLoading()`` closes.
    private let gate = DeliveryGate()

    /// The task that works out the answer, until ``stopLoading()`` cancels it. `var` because
    /// ``startLoading()`` sets it and ``stopLoading()`` takes it.
    private var answering: Task<Void, Never>?

    /// Takes every request: a session that lists this class sends only to this slot's server.
    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    /// The request as it came, since the server matches it as the code under test sent it.
    /// Apple's loading system asks for it before loading; Linux's never does, so
    /// ``startLoading()`` records this form on every platform.
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    /// Records the request in its canonical form and starts the task that answers it.
    override func startLoading() {
        let recorded = RecordedRequest(Self.canonicalRequest(for: request))
        let slot = Slot.key - 1
        let loading = LoadingRequest(loading: self)
        let gate = gate
        let task = Task {
            let outcome = await ServerRegistry.shared.answer(recorded, inSlot: slot)
            gate.deliver {
                deliver(outcome, for: recorded.url, through: loading.loading)
            }
        }
        lock.lock()
        answering = task
        lock.unlock()
    }

    /// Closes the gate and cancels the task that answers the request, so a held or delayed answer
    /// is never given, and an answer being given finishes before this returns.
    override func stopLoading() {
        gate.close()
        lock.lock()
        let task = answering
        answering = nil
        lock.unlock()
        task?.cancel()
    }
}

/// Makes giving a request's answer and stopping the request one step each: an answer is given in
/// full or not at all, and never once the request is stopped.
///
/// Conformances:
/// - `@unchecked Sendable`, so the task that answers the request can take it: ``closed`` is read
///   and written only under `lock`.
private final class DeliveryGate: @unchecked Sendable {
    /// Guards ``closed``. Recursive, since the loading system may stop the request from inside a
    /// callback the answer gives, on the same thread.
    private let lock = NSRecursiveLock()

    /// Whether the request was stopped. `var` because ``close()`` sets it.
    private var closed = false

    /// Runs `delivery`, unless the request was stopped, and keeps it from being stopped until
    /// `delivery` returns.
    func deliver(_ delivery: () -> Void) {
        lock.lock()
        defer {
            lock.unlock()
        }
        guard !closed else {
            return
        }
        delivery()
    }

    /// Stops the request, once any answer being given is given.
    func close() {
        lock.lock()
        closed = true
        lock.unlock()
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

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
/// cancels that task, so cancelling the session's task cancels the stub. Each loading attempt has
/// its own ``DeliveryGate``, which every callback to the session passes and ``stopLoading()``
/// closes: once ``stopLoading()`` returns, that attempt gives the session no callback. A
/// ``startLoading()`` while an attempt is under way, as a task resumed twice makes on Linux,
/// keeps that attempt, so the request is recorded and answered once.
///
/// On Linux, every callback runs on the queue the loading system runs the session's task on, the
/// one it calls ``startLoading()`` and ``stopLoading()`` on. The callbacks there look the task up
/// in its session's list of tasks, which that queue alone may read or change, so a callback from
/// another thread can read the list while another task is added or removed, and crash.
///
/// Not `Sendable`: the loading system makes and calls it. The task it starts reaches it only as a
/// plain `URLProtocol`, to give back the answer, so the task captures no slot type.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
final class StubProtocol<Slot: ServerSlot>: URLProtocol {
    /// Guards ``answering`` and ``gate``.
    private let lock = NSLock()

    /// The gate of the loading attempt under way, until ``stopLoading()`` closes it. `var`
    /// because each ``startLoading()`` sets a new one and ``stopLoading()`` takes it.
    private var gate: DeliveryGate?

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

    /// Records the request in its canonical form and starts the task that answers it, unless an
    /// attempt is already under way or the session's task has already ended. A body that can't be
    /// read fails the request without reaching the server.
    override func startLoading() {
        // On Linux, a task cancelled just as it is resumed can be stopped and failed before it is
        // started. Its session has dropped it by then, so it gets no answer.
        guard !hasEnded(task) else {
            return
        }
        let canonical = Self.canonicalRequest(for: request)
        let reading = Result { try RecordedRequest(canonical) }
        let slot = Slot.key - 1
        let loading = LoadingRequest(loading: self)
        let attemptGate = DeliveryGate()
        let taskQueue = workQueue(of: task)
        // The gate and the task are stored under the lock. The task may start a callback before
        // the lock is released, but a stop, even one from inside that callback, waits on the lock,
        // so it always finds both.
        // A start with no stop since the last one, as a repeated resume makes on Linux, keeps the
        // attempt under way, so the request is recorded and answered once.
        lock.lock()
        defer {
            lock.unlock()
        }
        guard gate == nil else {
            return
        }
        gate = attemptGate
        answering = Task {
            let outcome = await answer(reading, inSlot: slot)
            give(outcome, for: canonical.url, through: loading, gate: attemptGate, on: taskQueue)
        }
    }

    /// Closes this attempt's gate and cancels the task that answers it, so a held or delayed answer
    /// is never given, and a callback under way finishes before this returns.
    override func stopLoading() {
        lock.lock()
        let task = answering
        let attemptGate = gate
        answering = nil
        gate = nil
        lock.unlock()
        attemptGate?.close()
        task?.cancel()
    }
}

/// Makes each callback to the session and stopping a loading attempt one step each: no callback
/// runs once the attempt is stopped, and stopping waits for a callback under way.
///
/// Conformances:
/// - `@unchecked Sendable`, so the task that answers the request can take it: ``closed`` is read
///   and written only under `lock`.
private final class DeliveryGate: @unchecked Sendable {
    /// Guards ``closed``. Recursive, since the loading system may stop the request from inside a
    /// callback the answer gives, on the same thread.
    private let lock = NSRecursiveLock()

    /// Whether the attempt was stopped. `var` because ``close()`` sets it.
    private var closed = false

    /// Runs `callback`, unless the attempt was stopped, and keeps it from being stopped until
    /// `callback` returns.
    func send(_ callback: () -> Void) {
        lock.lock()
        defer {
            lock.unlock()
        }
        guard !closed else {
            return
        }
        callback()
    }

    /// Stops the attempt, once a callback under way returns.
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

/// The answer of the server in `slot` for the request `reading` recorded, or the error that
/// reading its body failed with.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
private func answer(
    _ reading: Result<RecordedRequest, any Error>,
    inSlot slot: Int
) async -> Result<StubResponse, any Error> {
    switch reading {
    case .success(let recorded):
        await ServerRegistry.shared.answer(recorded, inSlot: slot)
    case .failure(let error):
        .failure(error)
    }
}

/// Whether `task` was cancelled or has finished, so its session no longer takes callbacks for it.
private func hasEnded(_ task: URLSessionTask?) -> Bool {
    switch task?.state {
    case .canceling, .completed:
        true
    case .running, .suspended, nil:
        false
    @unknown default:
        false
    }
}

/// The queue the loading system runs `task` on, or `nil` where it has none to find.
///
/// On Linux, Foundation keeps the queue in the task's `workQueue` property, which it doesn't make
/// public, so this reads it by reflection, and gives `nil` if a later Foundation renames it.
/// Apple's loading system takes callbacks from any thread, so there it is always `nil`.
private func workQueue(of task: URLSessionTask?) -> DispatchQueue? {
    #if canImport(FoundationNetworking)
        guard let task else {
            return nil
        }
        // `var` because the search moves from the task's own class up to each superclass in turn.
        var classMirror: Mirror? = Mirror(reflecting: task)
        while let currentMirror = classMirror {
            let queue = currentMirror.children.first { child in child.label == "workQueue" }
            if let workQueue = queue?.value as? DispatchQueue {
                return workQueue
            }
            classMirror = currentMirror.superclassMirror
        }
        return nil
    #else
        return nil
    #endif
}

/// Gives `loading`'s session `outcome` on `taskQueue`, the queue the loading system runs the
/// session's task on, or on the calling thread where there is none.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
private func give(
    _ outcome: Result<StubResponse, any Error>,
    for url: URL?,
    through loading: LoadingRequest,
    gate: DeliveryGate,
    on taskQueue: DispatchQueue?
) {
    guard let taskQueue else {
        deliver(outcome, for: url, through: loading.loading, gate: gate)
        return
    }
    taskQueue.async {
        deliver(outcome, for: url, through: loading.loading, gate: gate)
    }
}

/// Gives `loading`'s session `outcome`: the response and its body, or the error, each callback
/// through `gate`, so none runs once the attempt is stopped, even from inside an earlier one.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
private func deliver(
    _ outcome: Result<StubResponse, any Error>,
    for url: URL?,
    through loading: URLProtocol,
    gate: DeliveryGate
) {
    do {
        let response = try outcome.get()
        let status = response.status
        let headers = response.headers
        if let url,
            let reply = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
        {
            gate.send {
                loading.client?.urlProtocol(loading, didReceive: reply, cacheStoragePolicy: .notAllowed)
            }
        }
        gate.send {
            loading.client?.urlProtocol(loading, didLoad: response.body)
        }
        gate.send {
            loading.client?.urlProtocolDidFinishLoading(loading)
        }
    } catch {
        gate.send {
            loading.client?.urlProtocol(loading, didFailWithError: error)
        }
    }
}

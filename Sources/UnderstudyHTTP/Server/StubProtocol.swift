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
        let timeout = requestTimeout(of: canonical, in: task)
        let filelessDownload = getsNoDownloadFile(task)
        let slot = Slot.key - 1
        let loading = LoadingRequest(loading: self, filelessEnd: nil)
        let attemptGate = DeliveryGate()
        let taskQueue = task.flatMap(workQueue(of:))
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
            let served = await answer(reading, inSlot: slot, timeout: timeout, filelessDownload: filelessDownload)
            let answered = LoadingRequest(loading: loading.loading, filelessEnd: served.filelessEnd)
            guard case .success(let response) = served.outcome, let pace = pacing(of: response) else {
                give(served.outcome, for: canonical.url, through: answered, gate: attemptGate, on: taskQueue)
                return
            }
            let delivery = PacedDelivery(
                response: response,
                pacing: Pacing(interval: pace, start: served.answeredAt, timeout: timeout),
                url: canonical.url,
                request: answered,
                gate: attemptGate,
                deliveryQueue: taskQueue ?? DispatchQueue(label: "UnderstudyHTTP.pacedBody")
            )
            await delivery.run()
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
final class DeliveryGate: @unchecked Sendable {
    /// Guards ``closed`` and ``closingActions``. Recursive, since the loading system may stop the
    /// request from inside a callback the answer gives, on the same thread.
    private let lock = NSRecursiveLock()

    /// Whether the attempt was stopped. `var` because ``close()`` sets it.
    private var closed = false

    /// What runs when the attempt is stopped. `var` because ``whenClosed(_:)`` adds to it and
    /// ``close()`` takes it.
    private var closingActions: [@Sendable () -> Void] = []

    /// Runs `callback`, unless the attempt was stopped, and keeps it from being stopped until
    /// `callback` returns; runs `skipped` instead once the attempt was stopped.
    func send(otherwise skipped: () -> Void = { }, _ callback: () -> Void) {
        lock.lock()
        defer {
            lock.unlock()
        }
        guard !closed else {
            skipped()
            return
        }
        callback()
    }

    /// Runs `action` once the attempt is stopped. Call it from a callback ``send(_:)`` runs, so
    /// the attempt is not stopped yet.
    func whenClosed(_ action: @escaping @Sendable () -> Void) {
        lock.lock()
        closingActions.append(action)
        lock.unlock()
    }

    /// Stops the attempt, once a callback under way returns, then runs what waited for it.
    func close() {
        lock.lock()
        closed = true
        let actions = closingActions
        closingActions.removeAll()
        lock.unlock()
        for action in actions {
            action()
        }
    }
}

/// The protocol instance a request is loading in, handed to the task that answers it, with how
/// its body ends when it is a download that gets no file.
///
/// Conformances:
/// - `@unchecked Sendable`, so the task can take it. No lock guards it, as it has no state to
///   guard: its fields are `let`s, and the task only gives the instance's client the answer
///   once, which the loading system allows from any thread. `URLProtocol` itself isn't
///   `Sendable` in every SDK this supports, so the checked form doesn't compile.
struct LoadingRequest: @unchecked Sendable {
    /// The instance.
    let loading: URLProtocol

    /// How the body ends in place of finishing normally, or `nil` to finish it normally.
    let filelessEnd: FilelessEnd?
}

/// The answer of the server in `slot` for the request `reading` recorded, given within `timeout`
/// on the server's clock, or the error that reading its body failed with. `filelessDownload`
/// is passed on to the server.
private func answer(
    _ reading: Result<RecordedRequest, any Error>,
    inSlot slot: Int,
    timeout: Duration?,
    filelessDownload: Bool
) async -> ServedAnswer {
    switch reading {
    case .success(let recorded):
        await ServerRegistry.shared.answer(recorded, inSlot: slot, timeout: timeout, filelessDownload: filelessDownload)
    case .failure(let error):
        ServedAnswer(outcome: .failure(error), answeredAt: ServerInstant(nowOn: ContinuousClock()), filelessEnd: nil)
    }
}

/// The wait before each part of `response`'s body, or `nil` when its parts go at once, as a body
/// the test sends through a ``StubBodyStream`` always does.
private func pacing(of response: StubResponse) -> Duration? {
    response.stream == nil ? response.pace : nil
}

/// Whether `task` was cancelled or has finished, so its session no longer takes callbacks for it.
private func hasEnded(_ task: URLSessionTask?) -> Bool {
    let state = task?.state
    return state == .canceling || state == .completed
}

/// The queue the loading system runs `task` on, or `nil` where it has none to find.
///
/// On Linux, Foundation keeps the queue in the task's `workQueue` property, which it doesn't make
/// public, so this reads it by reflection, and gives `nil` if a later Foundation renames it.
/// Apple's loading system takes callbacks from any thread, so there it is always `nil`.
private func workQueue(of task: URLSessionTask) -> DispatchQueue? {
    #if canImport(FoundationNetworking)
        return storedValue(named: "workQueue", in: task) as? DispatchQueue
    #else
        return nil
    #endif
}

/// Whether `task` takes its body in one piece when it ends, as `data(for:)` and a completion
/// handler do, so the parts of a body must reach it joined. Call it on the task's queue.
///
/// On Linux, Foundation up to 6.4 gives such a task only the last part the stub sends: it keeps
/// each part in place of the one before. So the stub sends it the parts joined. The kind of reader
/// is in the session's record of the task, which Foundation doesn't make public, so this reads it
/// by reflection, on the task's queue, the only one that changes the record. It gives `false` if a
/// later Foundation renames it, so the parts go one by one, which a Foundation that keeps every
/// part reads whole. Apple's loading system keeps every part, so there it is always `false`.
func takesBodyWhole(_ task: URLSessionTask?) -> Bool {
    #if canImport(FoundationNetworking)
        let session = task.flatMap { loadingTask in storedValue(named: "session", in: loadingTask) }
        let registry = session.flatMap { taskSession in storedValue(named: "taskRegistry", in: taskSession) }
        let readerKinds = registry.flatMap { taskRegistry in storedValue(named: "behaviours", in: taskRegistry) }
        let readerKind = task.flatMap { loadingTask in (readerKinds as? [Int: Any])?[loadingTask.taskIdentifier] }
        let kindName = readerKind.map { kind in Mirror(reflecting: kind).children.first?.label ?? "\(kind)" }
        return kindName?.hasPrefix("dataCompletionHandler") ?? false
    #else
        return false
    #endif
}

#if canImport(FoundationNetworking)
    /// The stored property `name` of `instance`, looked up through its class and superclasses and
    /// unwrapped if it is an optional, or `nil` where it has none.
    func storedValue(named name: String, in instance: Any) -> Any? {
        let classMirrors = sequence(first: Mirror(reflecting: instance), next: \.superclassMirror)
        let property = classMirrors.lazy.flatMap(\.children).first { child in child.label == name }
        let valueMirror = property.map { found in Mirror(reflecting: found.value) }
        let isOptional = valueMirror?.displayStyle == .optional
        return isOptional ? valueMirror?.children.first?.value : property?.value
    }
#endif

/// Gives `loading`'s session `outcome` on `taskQueue`, the queue the loading system runs the
/// session's task on, or on a global queue where there is none, as on Apple platforms.
private func give(
    _ outcome: Result<StubResponse, any Error>,
    for url: URL?,
    through loading: LoadingRequest,
    gate: DeliveryGate,
    on taskQueue: DispatchQueue?
) {
    let deliveryQueue = taskQueue ?? DispatchQueue.global()
    deliveryQueue.async {
        deliver(outcome, for: url, through: loading, gate: gate, on: deliveryQueue)
    }
}

/// Gives `loading`'s session `outcome`: the response, its body part by part, and the end of the
/// body or the error it fails with; or only the error. A body the test sends through a
/// ``StubBodyStream`` goes on from `deliveryQueue` as the test sends it. Each callback goes through
/// `gate`, so none runs once the attempt is stopped, even from inside an earlier one.
private func deliver(
    _ outcome: Result<StubResponse, any Error>,
    for url: URL?,
    through request: LoadingRequest,
    gate: DeliveryGate,
    on deliveryQueue: DispatchQueue
) {
    let loading = request.loading
    do {
        let response = try outcome.get()
        sendHead(of: response, for: url, through: request, gate: gate)
        if let bodyStream = response.stream {
            hand(request, to: bodyStream, gate: gate, on: deliveryQueue, failingWith: response.failure)
            return
        }
        let parts = takesBodyWhole(loading.task) ? [response.body] : response.parts
        for part in parts {
            gate.send {
                loading.client?.urlProtocol(loading, didLoad: part)
            }
        }
        if let failure = response.failure {
            gate.send {
                loading.client?.urlProtocol(loading, didFailWithError: failure)
            }
        } else {
            gate.send {
                request.finishLoading()
            }
        }
    } catch {
        gate.send {
            loading.client?.urlProtocol(loading, didFailWithError: error)
        }
    }
}

/// Makes `bodyStream` send `request`'s body as the test sends it, and stops it when the attempt
/// is stopped, even one stopped before the stream could take the request; fails the request with
/// `URLError(.resourceUnavailable)` when the stream already answers another one or was stopped.
private func hand(
    _ request: LoadingRequest,
    to bodyStream: StubBodyStream,
    gate: DeliveryGate,
    on deliveryQueue: DispatchQueue,
    failingWith scriptedFailure: URLError?
) {
    let loading = request.loading
    let reader = streamReader(for: request, gate: gate, on: deliveryQueue, failingWith: scriptedFailure)
    let stopStream: @Sendable () -> Void = {
        bodyStream.stop(readBy: reader)
    }
    // Inside the gate, so the stop can't come between the attach and the action that stops the
    // stream: closing the gate waits for this callback. An attempt stopped before it stops the
    // stream at once, so a send throws `CancellationError` as it does after any cancel, unless
    // the stream already answers another request.
    gate.send(otherwise: stopStream) {
        guard bodyStream.attach(reader) else {
            loading.client?.urlProtocol(loading, didFailWithError: URLError(.resourceUnavailable))
            return
        }
        gate.whenClosed(stopStream)
    }
}

/// The reader a ``StubBodyStream`` hands `request`'s body to: each callback runs on
/// `deliveryQueue` and goes through `gate`, and a body that ends normally fails with
/// `scriptedFailure` when the response was scripted to.
private func streamReader(
    for request: LoadingRequest,
    gate: DeliveryGate,
    on deliveryQueue: DispatchQueue,
    failingWith scriptedFailure: URLError?
) -> StreamReader {
    let loading = request.loading
    return StreamReader(
        queue: deliveryQueue,
        takesBodyWhole: takesBodyWhole(loading.task),
        scriptedFailure: scriptedFailure,
        load: { part in
            // `var` because the gate's callback sets it, once the gate lets the part through.
            var delivered = false
            gate.send {
                // A cancelled task takes no part, though its loading may not have stopped yet:
                // Apple stops it later, on a queue of its own. An empty part reaches no reader,
                // but is taken only while the gate is open and the task runs.
                delivered = !isCancelled(request.loading.task)
                if delivered, !part.isEmpty {
                    request.loading.client?.urlProtocol(request.loading, didLoad: part)
                }
            }
            return delivered
        },
        end: { failure in
            gate.send {
                if let failure {
                    request.loading.client?.urlProtocol(request.loading, didFailWithError: failure)
                } else {
                    request.finishLoading()
                }
            }
            // The body ended, so nothing more goes through the gate. Closing it lets go of what
            // waits on it, which holds this reader, on Linux too, where a request that ends
            // normally never stops loading.
            gate.close()
        }
    )
}

/// Whether `task` was cancelled, which its state shows as soon as `cancel()` returns, before the
/// loading system stops the protocol.
func isCancelled(_ task: URLSessionTask?) -> Bool {
    [URLSessionTask.State.canceling, .completed].contains(task?.state ?? .running)
}

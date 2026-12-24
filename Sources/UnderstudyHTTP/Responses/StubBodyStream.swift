//
//  StubBodyStream.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A body the test sends part by part while the code under test reads it, for code that reacts to
/// each part as it comes, such as a price ticker or a feed of server-sent events.
///
/// A route answers with it through ``StubResponse/stream(_:status:headers:)``; the test then
/// sends each part, and ends the body with ``finish()`` or ``fail(with:)``:
///
/// ```swift
/// let priceStream = StubBodyStream()
/// server.route(.get, "/prices").willReturn(.stream(priceStream))
/// let watching = Task { await ticker.watch() }
///
/// try await priceStream.send(line: #"{"price": 10}"#)
/// // Wait for the ticker's own reaction, then check it.
///
/// priceStream.fail(with: URLError(.networkConnectionLost))
/// await watching.value
/// ```
///
/// ``send(_:within:)`` returns once the session has the part, not once the code under test has
/// read it: the loading system hands it to the reader a moment later, on the reader's own queue,
/// so a test waits for the reaction it checks. A data delegate's
/// `urlSession(_:dataTask:didReceive:)` and, on Apple platforms, `bytes(for:)` get each part as it
/// is sent. `data(for:)` and a completion handler get the parts joined once the body ends; on
/// Linux the stream keeps the parts for them until then, so there ``send(_:within:)`` returns as
/// soon as the stream holds the part.
///
/// One stream answers one request. A second request a route answers with the same stream fails
/// with `URLError(.resourceUnavailable)`; a route that answers several gives each its own stream.
/// Once the code under test cancels its request, the stream stops: a later
/// ``send(_:within:)`` throws `CancellationError`, and ``finish()`` and ``fail(with:)`` do
/// nothing. That holds for a request cancelled while a delayed answer waits too. On Linux,
/// suspending the task stops its loading as a cancel does, so it stops the stream; a resumed
/// task starts over and fails with `URLError(.resourceUnavailable)`, since a body half sent can't
/// start again.
///
/// Conformances:
/// - `@unchecked Sendable`, so a test can send parts from any task while the session reads them:
///   every stored `var` is read and written only under `lock`.
/// - `Equatable`, so a ``StubResponse`` that answers with it stays `Equatable`: two streams are
///   equal only when they are the same stream.
public final class StubBodyStream: @unchecked Sendable, Equatable {
    /// Guards every stored `var`.
    private let lock: NSLock

    /// The parts not handed to the reader yet, oldest first. `var` because the test adds to it and
    /// the reader takes from it.
    private var pendingParts: [PendingPart]

    /// The end the test asked for, once it did: the error to fail with, or `nil` to end normally.
    /// `var` because ``finish()`` or ``fail(with:)`` sets it.
    private var requestedEnd: URLError??

    /// The reader of the request the stream answers, once that request reaches it. `var` because
    /// the request comes after the stream is made.
    private var reader: StreamReader?

    /// Where the stream is in its life. `var` because the test's and the reader's calls move it on.
    private var phase: StreamPhase

    /// Whether a run of ``handOutPending()`` is under way, so parts reach the reader one at a time
    /// and in order. `var` because each run sets it and clears it.
    private var handingOut: Bool

    /// The parts kept for a reader that takes the body whole, joined. `var` because each part is
    /// added as it comes.
    private var heldBody: Data

    /// The key the next part's send gets. `var` because each send takes one.
    private var nextPartKey: Int

    /// Each send still waiting for its part to reach the session, by its part's key. `var` because
    /// sends are added and taken as their parts are handed over.
    private var waitingSends: [Int: CheckedContinuation<Void, any Error>]

    /// Creates a stream with no parts, which a route answers with through
    /// ``StubResponse/stream(_:status:headers:)``.
    public init() {
        lock = NSLock()
        pendingParts = []
        phase = StreamPhase.open
        handingOut = false
        heldBody = Data()
        nextPartKey = 0
        waitingSends = [:]
    }

    /// Whether `lhs` and `rhs` are the same stream.
    public static func == (lhs: StubBodyStream, rhs: StubBodyStream) -> Bool {
        lhs === rhs
    }

    /// Sends `part` to the request the stream answers, and returns once the session has it.
    ///
    /// - Parameters:
    ///   - part: The bytes to send; an empty part sends nothing the reader sees.
    ///   - seconds: How long to wait for a request to read the part, as `nextCall(within:)` in
    ///     Understudy waits for a call.
    /// - Throws: `CancellationError` when the code under test cancelled its request, and
    ///   ``StubPartNotSent`` when the body already ended or no request took the part in time; that
    ///   part is then never sent.
    public func send(_ part: Data, within seconds: Double = 1) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            lock.lock()
            if let refusal = sendRefusal() {
                lock.unlock()
                continuation.resume(throwing: refusal)
                return
            }
            let partKey = nextPartKey
            nextPartKey += 1
            waitingSends[partKey] = continuation
            pendingParts.append(PendingPart(key: partKey, bytes: part))
            let readerQueue = startHandingOut()
            lock.unlock()
            readerQueue?.async {
                self.handOutPending()
            }
            // A `nan` wait would put the deadline out of reach, so that part fails at once.
            DispatchQueue.global().asyncAfter(deadline: .now() + (seconds.isNaN ? 0 : seconds)) {
                self.expire(partKey, after: seconds)
            }
        }
    }

    /// Sends `line` followed by `\n`, and returns once the session has it.
    ///
    /// - Parameters:
    ///   - line: The text to send, without its line break.
    ///   - seconds: How long to wait for a request to read the line.
    /// - Throws: As ``send(_:within:)`` does.
    public func send(line: String, within seconds: Double = 1) async throws {
        try await send(Data("\(line)\n".utf8), within: seconds)
    }

    /// Ends the body normally once every part sent before it reaches the session, or with the
    /// error the response was scripted to fail with through ``StubResponse/failing(with:)``.
    /// Only the first ``finish()`` or ``fail(with:)`` counts.
    public func finish() {
        end(failingWith: nil)
    }

    /// Fails the connection with `error`, such as `URLError(.networkConnectionLost)`, once every
    /// part sent before it reaches the session. Only the first ``finish()`` or ``fail(with:)``
    /// counts.
    public func fail(with error: URLError) {
        end(failingWith: error)
    }

    /// Gives the stream `newReader`, the reader of the request it answers, and starts handing it
    /// what the test sent; `false` when the stream already answers another request, or was
    /// stopped because a request it was about to answer was stopped.
    func attach(_ newReader: StreamReader) -> Bool {
        lock.lock()
        guard reader == nil, phase != .stopped else {
            lock.unlock()
            return false
        }
        reader = newReader
        let readerQueue = startHandingOut()
        lock.unlock()
        readerQueue?.async {
            self.handOutPending()
        }
        return true
    }

    /// Stops the stream once the request `stoppingReader` reads for is stopped, so nothing more is
    /// sent, even when that request was stopped before the stream took it, or `nil` when it was
    /// stopped before it had a reader. A stream that already answers another request keeps
    /// sending to it. A send still waiting for its part throws
    /// `CancellationError` when its time is up. A body that already ended stays ended.
    func stop(readBy stoppingReader: StreamReader?) {
        lock.lock()
        let stops = reader == nil || reader === stoppingReader
        phase = stops && phase != .ended ? .stopped : phase
        pendingParts = stops ? [] : pendingParts
        lock.unlock()
    }

    /// The error a send throws at once, or `nil` when the stream takes parts: `CancellationError`
    /// once the request was cancelled, ``StubPartNotSent`` once the body ended. Call it under
    /// `lock`.
    private func sendRefusal() -> (any Error)? {
        switch phase {
        case .open:
            nil
        case .ending, .ended:
            StubPartNotSent.afterEnd
        case .stopped:
            CancellationError()
        }
    }

    /// Asks for the end of the body, failing with `error` or ending normally when it is `nil`,
    /// unless the body already ended or the stream stopped.
    private func end(failingWith error: URLError?) {
        lock.lock()
        guard phase == .open else {
            lock.unlock()
            return
        }
        phase = .ending
        requestedEnd = .some(error)
        let readerQueue = startHandingOut()
        lock.unlock()
        readerQueue?.async {
            self.handOutPending()
        }
    }

    /// Marks a run of ``handOutPending()`` as under way and gives the queue to run it on, or `nil`
    /// when there is no reader yet or a run is already under way. Call it under `lock`.
    private func startHandingOut() -> DispatchQueue? {
        guard let reader, !handingOut else {
            return nil
        }
        handingOut = true
        return reader.queue
    }

    /// Hands the reader each pending part, one at a time, and resumes each part's send once the
    /// session has it; then the end, once the test asked for it. Runs on the reader's queue.
    private func handOutPending() {
        while let (reader, step) = nextStep() {
            switch step {
            case .part(let part):
                handOut(part, to: reader)
            case .end(let failure):
                finishBody(failingWith: failure ?? reader.scriptedFailure, for: reader)
            }
        }
    }

    /// The reader and what to hand it next, taken from what is pending, or `nil`, ending the run,
    /// when there is nothing to hand out now.
    private func nextStep() -> (StreamReader, StreamStep)? {
        lock.lock()
        defer {
            lock.unlock()
        }
        guard let reader, phase != .stopped, phase != .ended else {
            handingOut = false
            return nil
        }
        if !pendingParts.isEmpty {
            return (reader, .part(pendingParts.removeFirst()))
        }
        guard let requestedEnd else {
            handingOut = false
            return nil
        }
        phase = .ended
        return (reader, .end(failure: requestedEnd))
    }

    /// Gives `reader` `part`, or keeps it when the reader takes the body whole, and resumes the
    /// part's send. An empty part reaches no reader. A part the session no longer takes, as its
    /// request was cancelled, fails its send with `CancellationError` and stops the stream.
    private func handOut(_ part: PendingPart, to reader: StreamReader) {
        let taken = reader.takesBodyWhole || reader.load(part.bytes)
        lock.lock()
        if reader.takesBodyWhole {
            heldBody.append(part.bytes)
        }
        // A part the session no longer takes stops the stream, as the cancel will once the
        // loading system stops the request, which on Apple platforms comes later.
        phase = taken ? phase : .stopped
        pendingParts = taken ? pendingParts : []
        let send = waitingSends.removeValue(forKey: part.key)
        lock.unlock()
        let outcome: Result<Void, any Error> = taken ? .success(()) : .failure(CancellationError())
        send?.resume(with: outcome)
    }

    /// Ends `reader`'s body, failing with `failure` or ending normally when it is `nil`, after
    /// giving it the kept parts when it takes the body whole.
    private func finishBody(failingWith failure: URLError?, for reader: StreamReader) {
        lock.lock()
        let wholeBody = heldBody
        lock.unlock()
        if reader.takesBodyWhole, failure == nil, !wholeBody.isEmpty {
            _ = reader.load(wholeBody)
        }
        reader.end(failure)
    }

    /// Fails the send of part `partKey` when its time is up and the part is still waiting: with
    /// ``StubPartNotSent`` when no request took it within `seconds`, so it is dropped, or with
    /// `CancellationError` when the request was cancelled. A part already on its way to the
    /// session is left to arrive.
    private func expire(_ partKey: Int, after seconds: Double) {
        lock.lock()
        let isPending = pendingParts.contains { pendingPart in pendingPart.key == partKey }
        let isStopped = phase == .stopped
        // Only a part still waiting is failed; a sent part's send is no longer in the list.
        let send = isPending || isStopped ? waitingSends.removeValue(forKey: partKey) : nil
        pendingParts.removeAll { pendingPart in pendingPart.key == partKey }
        lock.unlock()
        let notSent: any Error = isStopped ? CancellationError() : StubPartNotSent.notTaken(within: seconds)
        send?.resume(throwing: notSent)
    }
}

/// The request a ``StubBodyStream`` answers, as the stream sees it: where and how to hand it the
/// body. The stub's protocol class makes it.
///
/// Conformances:
/// - `Sendable`, so the stream can keep it: it holds only constants and `@Sendable` closures.
final class StreamReader: Sendable {
    /// The queue every callback to the session runs on.
    let queue: DispatchQueue

    /// Whether the request takes its body whole, so the stream keeps the parts until the end.
    let takesBodyWhole: Bool

    /// The error the response was scripted to fail with once the body ends normally.
    let scriptedFailure: URLError?

    /// Gives the session a part; `false` when the session no longer takes parts.
    let load: @Sendable (Data) -> Bool

    /// Ends the body, failing with the error or ending normally when it is `nil`.
    let end: @Sendable (URLError?) -> Void

    /// Creates a reader with each of its parts.
    init(
        queue: DispatchQueue,
        takesBodyWhole: Bool,
        scriptedFailure: URLError?,
        load: @escaping @Sendable (Data) -> Bool,
        end: @escaping @Sendable (URLError?) -> Void
    ) {
        self.queue = queue
        self.takesBodyWhole = takesBodyWhole
        self.scriptedFailure = scriptedFailure
        self.load = load
        self.end = end
    }
}

/// A part the test sent, not handed to the reader yet.
private struct PendingPart {
    /// The key of the send waiting for it.
    let key: Int

    /// The part's bytes.
    let bytes: Data
}

/// What a ``StubBodyStream`` hands its reader next.
private enum StreamStep {
    /// A part.
    case part(PendingPart)

    /// The end of the body, failing with `failure`, or ending normally when it is `nil`.
    case end(failure: URLError?)
}

/// Where a ``StubBodyStream`` is in its life.
private enum StreamPhase {
    /// Taking parts.
    case open

    /// The test asked for the end; the parts before it are still on their way.
    case ending

    /// The body ended.
    case ended

    /// The request was cancelled, so nothing more is sent.
    case stopped
}

//
//  StreamBuffer.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The values a test fed that nobody read yet, and the reads waiting for one: what a
/// ``StreamFeed`` and a ``ThrowingStreamFeed`` keep behind their stream.
///
/// The stream asks for each value with ``next()``, which is how the buffer knows that the code
/// under test is listening.
///
/// Constraint: `Failure: Error`, because it is what a throwing feed's stream ends with, and `Never`
/// for a feed that can't throw.
///
/// Conformances:
/// - `@unchecked Sendable`, because the test feeds it from its own task while the code under test
///   reads in another; every stored `var` is read and written under `lock`. An `Element` that isn't
///   `Sendable` comes in as `sending`, and one read takes it out.
/// - `EndsWithTest`, so `.verifiesMocks` finishes a feed the test left open.
final class StreamBuffer<Element, Failure: Error>: EndsWithTest, @unchecked Sendable {
    /// What one read gives: a value, `nil` once the stream has ended, or the error it ends with.
    typealias Read = Result<Element?, Failure>

    /// Guards every stored `var` below.
    private let lock: NSLock

    /// The values nobody read yet, oldest first. `var` because the test adds to it and each read
    /// takes one.
    private var values: [Element]

    /// The reads waiting for a value, oldest first. `var` because a read that finds no value adds
    /// itself, and a value or the end takes it.
    private var reads: [CheckedContinuation<Read, Never>]

    /// Whether the stream has ended, so later values are dropped. `var` because the first end sets
    /// it.
    private var hasEnded: Bool

    /// The error the stream ends with, until a read takes it. `var` because the end sets it and one
    /// read takes it.
    private var failure: Failure?

    /// Whether the stream was asked for a value. `var` because the first read sets it.
    private var hasListener: Bool

    /// The waits for the first read. `var` because each wait adds itself, and the first read takes
    /// them all.
    private var listenerWaits: [Delivery<Bool>]

    /// Creates an empty buffer, and lists it with `.verifiesMocks` when the test runs with it.
    init() {
        lock = NSLock()
        values = []
        reads = []
        hasEnded = false
        hasListener = false
        listenerWaits = []
        MockRegistry.current.get()?.endWithTest(self)
    }

    /// What a read gives at the end of the stream: `failure`, or `nil` when there is none left.
    private static func end(with failure: Failure?) -> Read {
        failure.map(Read.failure) ?? .success(nil)
    }

    /// Gives `value` to the oldest waiting read, or keeps it for the next one. Drops it once the
    /// stream has ended.
    func add(_ value: sending Element) {
        lock.lock()
        guard !hasEnded else {
            lock.unlock()
            return
        }
        guard !reads.isEmpty else {
            values.append(value)
            lock.unlock()
            return
        }
        let read = reads.removeFirst()
        lock.unlock()
        read.resume(returning: .success(value))
    }

    /// Ends the stream after the values already added, with `failure` when there is one. Only the
    /// first end counts.
    func end(throwing failure: Failure? = nil) {
        lock.lock()
        guard !hasEnded else {
            lock.unlock()
            return
        }
        hasEnded = true
        let waiting = reads
        reads = []
        self.failure = waiting.isEmpty ? failure : nil
        lock.unlock()
        waiting.first?.resume(returning: Self.end(with: failure))
        for read in waiting.dropFirst() {
            read.resume(returning: Self.end(with: nil))
        }
    }

    /// Ends the stream normally, once the test has ended.
    func endWithTest() {
        end()
    }

    /// The next value, waiting for one; `nil` once the stream has ended. Cancelling the task that
    /// reads ends the stream, as it ends one made from a continuation.
    func next() async throws(Failure) -> sending Element? {
        startListening()
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                read(with: continuation)
            }
        } onCancel: {
            end()
        }
        return try result.get()
    }

    /// Waits until the stream was asked for a value, and throws ``StreamNotListenedTo`` when
    /// nothing asks within `seconds`.
    func untilListening(within seconds: Double) async throws {
        let wait = Delivery<Bool>()
        guard addListenerWait(wait) else {
            return
        }
        wait.expire(after: seconds)
        guard await wait.value() == true else {
            throw StreamNotListenedTo(seconds: seconds)
        }
    }

    /// Notes that the stream was asked for a value, and ends every wait for that.
    private func startListening() {
        lock.lock()
        hasListener = true
        let waits = listenerWaits
        listenerWaits = []
        lock.unlock()
        for wait in waits {
            _ = wait.deliver(true)
        }
    }

    /// Adds `wait` for the first read; `false` when the stream was already asked for a value.
    private func addListenerWait(_ wait: Delivery<Bool>) -> Bool {
        lock.lock()
        defer {
            lock.unlock()
        }
        if !hasListener {
            listenerWaits.append(wait)
        }
        return !hasListener
    }

    /// Resumes `continuation` with the oldest value or the end, or keeps it until one comes.
    private func read(with continuation: CheckedContinuation<Read, Never>) {
        lock.lock()
        guard !values.isEmpty || hasEnded else {
            reads.append(continuation)
            lock.unlock()
            return
        }
        guard values.isEmpty else {
            let value = values.removeFirst()
            lock.unlock()
            continuation.resume(returning: .success(value))
            return
        }
        let failure = failure
        self.failure = nil
        lock.unlock()
        continuation.resume(returning: Self.end(with: failure))
    }
}

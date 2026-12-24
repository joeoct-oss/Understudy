//
//  StreamFeed.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// An `AsyncStream` the test feeds one value at a time while the code under test reads it.
///
/// The code under test gets ``stream``, and the test decides when each value comes and when the
/// stream ends:
///
/// ```swift
/// let feed = StreamFeed<Decimal>()
/// service.pricesSpy.willReturn(feed.stream)
/// let watching = Task { await ticker.watch() }
///
/// try await feed.untilListening()
/// feed.yield(10)
/// feed.yield(11)
/// feed.finish()
/// await watching.value
/// #expect(ticker.shown == [10, 11])
/// ```
///
/// ``yield(_:)`` returns at once, not when the code under test has read the value, so a test waits
/// for the reaction it checks. Cancelling the task that reads ends the stream, as it ends any
/// `AsyncStream`.
///
/// A stream left open keeps its reader waiting, so finish it. In a test that runs with
/// `.verifiesMocks`, a feed made during the test is finished when the test ends.
///
/// Conformances:
/// - `SpyFeed`, so a spy can answer each call with a feed of its own.
/// - `Sendable` when `Element` is, so a test can feed it from any task: it holds a stream, which is
///   `Sendable` then, and a buffer that guards its values with a lock.
public struct StreamFeed<Element>: SpyFeed {
    /// The values the test fed, behind the stream.
    private let buffer: StreamBuffer<Element, Never>

    /// The stream the code under test reads. It gives each value to one reader, so iterate it once.
    public let stream: AsyncStream<Element>

    /// Creates a feed with no values, whose stream waits for the first one.
    public init() {
        let buffer = StreamBuffer<Element, Never>()
        self.buffer = buffer
        stream = AsyncStream {
            await buffer.next()
        }
    }

    /// Gives `value` to the code under test, after the values already fed. A value fed before the
    /// code listens waits for it, however many there are, and one fed after the stream ended is
    /// dropped.
    public func yield(_ value: sending Element) {
        buffer.add(value)
    }

    /// Ends the stream once the code under test has read every value already fed. Only the first
    /// end counts.
    public func finish() {
        buffer.end()
    }

    /// Waits until the code under test has asked the stream for its first value, so the test knows
    /// that its loop is running. Returns at once when it already has.
    ///
    /// - Parameter seconds: How long to wait in real time, a second unless the test gives more.
    /// - Throws: ``StreamNotListenedTo`` when nothing asks in time.
    public func untilListening(within seconds: Double = 1) async throws {
        guard await buffer.isListenedTo(within: seconds) else {
            throw StreamNotListenedTo(seconds: seconds)
        }
    }
}

extension StreamFeed: Sendable where Element: Sendable { }

//
//  ThrowingStreamFeed.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A ``StreamFeed`` for an `AsyncThrowingStream`, which the test can also end with an error.
///
/// ```swift
/// let feed = ThrowingStreamFeed<Decimal>()
/// service.pricesSpy.willReturn(feed.stream)
/// let watching = Task { await ticker.watch() }
///
/// feed.yield(10)
/// feed.finish(throwing: PriceError.offline)
/// await watching.value
/// #expect(ticker.message == "Prices are offline")
/// ```
///
/// Its stream fails with `any Error`, the one error type Swift lets an `AsyncThrowingStream` have
/// when it asks for its values one at a time.
///
/// Conformances:
/// - `SpyFeed`, so a spy can answer each call with a feed of its own.
/// - `Sendable` when `Element` is, so a test can feed it from any task: it holds a stream, which is
///   `Sendable` then, and a buffer that guards its values with a lock.
public struct ThrowingStreamFeed<Element>: SpyFeed {
    /// The values the test fed, behind the stream.
    private let buffer: StreamBuffer<Element, any Error>

    /// The stream the code under test reads. It gives each value to one reader, so iterate it once.
    public let stream: AsyncThrowingStream<Element, any Error>

    /// Creates a feed with no values, whose stream waits for the first one.
    public init() {
        let buffer = StreamBuffer<Element, any Error>()
        self.buffer = buffer
        stream = AsyncThrowingStream {
            try await buffer.next()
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

    /// Ends the stream with `error`, once the code under test has read every value already fed.
    /// Only the first end counts.
    public func finish(throwing error: any Error) {
        buffer.end(throwing: error)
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

extension ThrowingStreamFeed: Sendable where Element: Sendable { }

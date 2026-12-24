//
//  StreamFeeds.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The feeds a spy made, one for each call it answered with a stream the test feeds.
///
/// Give it to a spy with ``Spy/init(returning:feeding:)`` or
/// ``ThrowingSpy/init(returning:feeding:)``. Each call then gets a stream of its own, and the test
/// takes the feed of the call it wants:
///
/// ```swift
/// _ = await service.pricesSpy.nextCall()
/// let feed = try #require(service.pricesFeeds.last)
/// feed.yield(10)
/// ```
///
/// A call's feed is here as soon as the call is recorded. A call the test answers with a stream of
/// its own adds none. The spy's `reset()` finishes every feed here and forgets them, and a test
/// that runs with `.verifiesMocks` finishes them when it ends.
///
/// Constraint: `Feed: SpyFeed`, so a new feed can be made for each call, and finished.
///
/// Conformances:
/// - `@unchecked Sendable` when `Feed` is, so a `Sendable` double can hold it next to its spy; the
///   feeds are read and written under a lock.
public final class StreamFeeds<Feed: SpyFeed> {
    /// Guards ``feeds``.
    private let lock: NSLock

    /// Every feed made, oldest first. `var` because each call adds one, and ``reset()`` drops them.
    private var feeds: [Feed]

    /// Every feed the spy made, in the order of the calls that got them.
    public var all: [Feed] {
        lock.lock()
        defer {
            lock.unlock()
        }
        return feeds
    }

    /// The feed of the most recent call that got one, or `nil` before the first.
    public var last: Feed? {
        all.last
    }

    /// Creates a list with no feeds, for one spy.
    public init() {
        lock = NSLock()
        feeds = []
        MockRegistry.current.get()?.endWithTest(self)
    }

    /// Finishes `feed`.
    private static func finish(_ feed: Feed) {
        feed.finish()
    }

    /// Makes a feed for one call, keeps it, and gives its stream.
    func nextStream() -> Feed.Stream {
        let feed = Feed()
        lock.lock()
        feeds.append(feed)
        lock.unlock()
        return feed.stream
    }

    /// Finishes every feed and forgets them.
    func reset() {
        lock.lock()
        let made = feeds
        feeds = []
        lock.unlock()
        made.forEach(Self.finish)
    }
}

extension StreamFeeds: @unchecked Sendable where Feed: Sendable { }

/// Conformances:
/// - `EndsWithTest`, so `.verifiesMocks` also finishes the feeds of calls made in a detached task,
///   which don't see the test's own list.
extension StreamFeeds: EndsWithTest {
    /// Finishes every feed, once the test has ended, and keeps them for the test to read.
    func endWithTest() {
        all.forEach(Self.finish)
    }
}

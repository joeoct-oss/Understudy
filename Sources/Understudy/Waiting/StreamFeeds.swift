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
/// its own adds none. When other calls can come before the test reads ``last``, take the feed from
/// ``all`` instead, by the call's place among those that got a feed: `all[0]` is the first one's.
///
/// The spy's `reset()` finishes every feed here and forgets them. A test that runs with
/// `.verifiesMocks` finishes them when it ends, so create the list during the test: one created
/// before it misses the calls of a detached task. Don't share it between tests either: the one that
/// created it finishes every feed here, the other's too. A call made once these feeds are finished
/// gets a stream that stays open, so code that reads again each time a stream ends waits instead of
/// spinning.
///
/// Constraint: `Feed: SpyFeed`, so a new feed can be made for each call, and finished.
///
/// Conformances:
/// - `@unchecked Sendable` when `Feed` is, so a `Sendable` double can hold it next to its spy; the
///   feeds are read and written under a lock.
public final class StreamFeeds<Feed: SpyFeed> {
    /// Guards ``feeds``.
    private let lock: NSLock

    /// Every feed made, oldest first. `var` because each call adds one, and ``forgetAll()``
    /// drops them.
    private var feeds: [Feed]

    /// The `.verifiesMocks` list that holds this one; `nil` when it was made outside such a test.
    /// `var` because it is weak, so the two don't keep each other alive; only ``init()`` sets it.
    private weak var registry: MockRegistry?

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
        registry = MockRegistry.current.get()
        registry?.endWithTest(self)
    }

    /// Makes a feed for one call, keeps it, and gives its stream. The test that lists these feeds
    /// finishes them, so a feed made during it isn't listed again on its own. One made during
    /// another test, by a spy the two share, is.
    func nextStream() -> Feed.Stream {
        let current = MockRegistry.current.get()
        let unlisted = current === registry ? nil : current
        let feed = MockRegistry.current.withValue(unlisted) { Feed() }
        lock.lock()
        feeds.append(feed)
        lock.unlock()
        return feed.stream
    }

    /// Forgets every feed, and gives them to the spy's reset to finish.
    func forgetAll() -> [Feed] {
        lock.lock()
        defer {
            lock.unlock()
        }
        let forgotten = feeds
        feeds = []
        return forgotten
    }
}

extension StreamFeeds: @unchecked Sendable where Feed: Sendable { }

/// Conformances:
/// - `EndsWithTest`, so `.verifiesMocks` also finishes the feeds of calls made in a detached task,
///   which don't see the test's own list.
extension StreamFeeds: EndsWithTest {
    /// Finishes every feed, once the test has ended, and keeps them for the test to read.
    func endWithTest() {
        for feed in all {
            feed.finish()
        }
    }
}

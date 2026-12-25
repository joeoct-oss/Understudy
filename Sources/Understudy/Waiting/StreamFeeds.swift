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
/// A held call with no scripted stream gets its feed when it is recorded, for
/// `resumeWithScriptedAnswer()`. When the test resumes that call with a stream of its own, the feed
/// stays here, and nothing reads it.
///
/// The spy's `reset()` finishes every feed here, another test's too, and forgets them. A test that
/// runs with `.verifiesMocks` finishes them when it ends, so create the list during the test: one
/// created before it misses the calls of a detached task. Don't share it between tests either: each
/// test with `.verifiesMocks` finishes the feeds of its own calls, but the one that created the
/// list also finishes those of a test without it. A call made once these feeds are finished gets a
/// stream that stays open, so code that reads again each time a stream ends waits instead of
/// spinning.
///
/// Constraint: `Feed: SpyFeed`, so a new feed can be made for each call, and finished.
///
/// Conformances:
/// - `@unchecked Sendable` when `Feed` is, so a `Sendable` double can hold it next to its spy; the
///   feeds are read and written under a lock.
public final class StreamFeeds<Feed: SpyFeed> {
    /// A feed made for one call, and whether another test finishes it.
    private struct Made {
        /// The feed the call got.
        let feed: Feed
        /// Whether the call came from another test with `.verifiesMocks`, which finishes the feed.
        let endsWithAnotherTest: Bool
    }

    /// A feed listed with the test whose call got it, which isn't the test that made this list.
    ///
    /// Conformances:
    /// - `EndsWithTest`, so that test finishes any kind of feed, one of the user's own too.
    private final class AnotherTestsFeed: EndsWithTest {
        /// The feed the call got.
        private let feed: Feed

        /// Creates the entry for `feed`.
        init(_ feed: Feed) {
            self.feed = feed
        }

        /// Finishes the feed, once the test whose call got it has ended.
        func endWithTest() {
            feed.finish()
        }
    }

    /// Guards ``made``.
    private let lock: NSLock

    /// Every feed made, oldest first. `var` because each call adds one, and ``forgetAll()``
    /// drops them.
    private var made: [Made]

    /// The `.verifiesMocks` list that holds this one; `nil` when it was made outside such a test.
    /// `var` because it is weak, so the two don't keep each other alive; only ``init()`` sets it.
    private weak var registry: MockRegistry?

    /// Every feed the spy made, in the order of the calls that got them.
    public var all: [Feed] {
        lock.lock()
        defer {
            lock.unlock()
        }
        return made.map(\.feed)
    }

    /// The feed of the most recent call that got one, or `nil` before the first.
    public var last: Feed? {
        lock.lock()
        defer {
            lock.unlock()
        }
        return made.last?.feed
    }

    /// Creates a list with no feeds, for one spy.
    public init() {
        lock = NSLock()
        made = []
        registry = MockRegistry.current.get()
        registry?.endWithTest(self)
    }

    /// Makes a feed for one call, keeps it, and gives its stream. The test that lists these feeds
    /// finishes them, so a feed never lists itself. One made during another test, by a spy the two
    /// share, is listed with that test.
    func nextStream() -> Feed.Stream {
        let current = MockRegistry.current.get()
        let anotherTest = current === registry ? nil : current
        let feed = MockRegistry.current.withValue(nil) { Feed() }
        anotherTest?.endWithTest(AnotherTestsFeed(feed))
        lock.lock()
        made.append(Made(feed: feed, endsWithAnotherTest: anotherTest != nil))
        lock.unlock()
        return feed.stream
    }

    /// Forgets every feed, and gives them to the spy's reset to finish.
    func forgetAll() -> [Feed] {
        lock.lock()
        defer {
            lock.unlock()
        }
        let forgotten = made.map(\.feed)
        made = []
        return forgotten
    }
}

extension StreamFeeds: @unchecked Sendable where Feed: Sendable { }

/// Conformances:
/// - `EndsWithTest`, so `.verifiesMocks` also finishes the feeds of calls made in a detached task,
///   which don't see the test's own list.
extension StreamFeeds: EndsWithTest {
    /// Finishes the feeds no other test finishes, once the test has ended, and keeps them for the
    /// test to read. A list that two tests share, such as a static spy's, can hold feeds that code
    /// in the other one still reads.
    func endWithTest() {
        lock.lock()
        let own = made.filter { entry in !entry.endsWithAnotherTest }
        lock.unlock()
        for entry in own {
            entry.feed.finish()
        }
    }
}

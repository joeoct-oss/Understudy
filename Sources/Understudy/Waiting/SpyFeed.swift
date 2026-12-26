//
//  SpyFeed.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A feed a spy can make for each call: ``StreamFeed`` or ``ThrowingStreamFeed``.
///
/// It lets one ``StreamFeeds`` hold either kind. There is no need to adopt it in a type of your
/// own; answer with your own stream through `willReturn(_:)` instead.
public protocol SpyFeed {
    /// The stream the code under test reads.
    associatedtype Stream

    /// The stream the spy answers with. The spy reads it while it records the call, so reading it
    /// must not use the spy.
    var stream: Stream { get }

    /// Creates a feed with no values. The spy calls it while it records the call, so it must not
    /// call the spy.
    init()

    /// Ends the stream once the code under test has read every value already fed. It must be safe
    /// to call twice: a spy's `reset()` finishes its feeds, and `.verifiesMocks` can finish the
    /// same ones again as the test ends.
    func finish()
}

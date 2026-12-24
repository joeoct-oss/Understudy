//
//  Ledger+Starting.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The answers a spy can start with.
extension Ledger {
    /// Creates a ledger with no calls that answers with `answer`.
    convenience init(answer: Answer) {
        self.init(standing: .scripted(answer), forgetFeeds: { { } })
    }

    /// Creates a ledger with no calls that answers with `answer`, or, when it is `nil`, gives each
    /// call the output `wrap` makes of a new stream from `feeds`. A reset finishes the feeds.
    ///
    /// Constraint: `Feed: SpyFeed`, so `feeds` can make a stream for each call.
    convenience init<Feed: SpyFeed>(
        answer: Output?,
        feeding feeds: StreamFeeds<Feed>,
        wrap: @escaping (Feed.Stream) -> Output
    ) {
        let standing =
            answer.map { answer in StandingAnswer.scripted(.value(answer)) }
            ?? .fed { wrap(feeds.nextStream()) }
        self.init(standing: standing) {
            let forgotten = feeds.forgetAll()
            return {
                for feed in forgotten {
                    feed.finish()
                }
            }
        }
    }
}

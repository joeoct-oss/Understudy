//
//  StreamNotListenedTo.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The error `untilListening(within:)` throws on a ``StreamFeed`` or a ``ThrowingStreamFeed`` when
/// nothing asks its stream for a value in time.
///
/// Conformances:
/// - `Error`, so the wait throws it; it stores only a number, which is `Sendable`.
/// - `CustomStringConvertible`, so a test that stops on it says what it waited for.
public struct StreamNotListenedTo: Error, CustomStringConvertible {
    /// How long the test waited, in seconds.
    public let seconds: Double

    /// The failure in words: "Nothing read the feed's stream within 1.0 seconds."
    public var description: String {
        "Nothing read the feed's stream within \(seconds) seconds."
    }

    /// Creates the error for a wait of `seconds`.
    public init(seconds: Double) {
        self.seconds = seconds
    }
}

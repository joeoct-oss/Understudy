//
//  StubPartNotSent.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The error ``StubBodyStream/send(_:within:)`` throws when its part can't be sent: the body
/// already ended, or no request took the part in time.
///
/// Conformances:
/// - `Equatable`, so a test can check which of the two it got.
/// - `CustomStringConvertible`, so a test that fails on it reads why.
public struct StubPartNotSent: Error, Equatable, CustomStringConvertible {
    /// The error for a part sent after ``StubBodyStream/finish()`` or
    /// ``StubBodyStream/fail(with:)``.
    static let afterEnd = Self(description: "The part was sent after the stream's body ended.")

    /// Why the part wasn't sent, in words.
    public let description: String

    /// The error for a part no request took within `seconds`.
    static func notTaken(within seconds: Double) -> Self {
        Self(description: "No request read the part within \(seconds) seconds.")
    }
}

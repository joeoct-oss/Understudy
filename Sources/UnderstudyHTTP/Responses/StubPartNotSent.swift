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
public enum StubPartNotSent: Error, Equatable, CustomStringConvertible {
    /// The part was sent after ``StubBodyStream/finish()`` or ``StubBodyStream/fail(with:)``.
    case afterEnd

    /// No request took the part within `seconds`.
    case notTaken(within: Double)

    /// Why the part wasn't sent, in words.
    public var description: String {
        switch self {
        case .afterEnd:
            "The part was sent after the stream's body ended."
        case .notTaken(let seconds):
            "No request read the part within \(seconds) seconds."
        }
    }
}

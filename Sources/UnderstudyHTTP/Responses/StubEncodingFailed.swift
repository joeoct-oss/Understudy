//
//  StubEncodingFailed.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing

/// The error a stub helper, such as ``StubResponse/json(_:status:encoder:sourceLocation:)``,
/// throws when the value it was given doesn't encode, carrying the encoder's error and the line
/// of the test that wrote the stub.
///
/// At the top of a test, it stops the test at the `try` that wrote the stub. Inside a route's
/// answer, such as `willAnswer { request in try .json(profile) }`, the ``StubServer`` fails the
/// request with `URLError(.badServerResponse)`, unless the code under test already cancelled it,
/// and either way fails the test at ``sourceLocation``: at ``StubServer/verify()`` or when the
/// server goes away, or, once the server is gone, as soon as the answer throws. A broken stub is
/// never mistaken for a scripted network failure. Any other error a route throws is still the
/// route's answer.
///
/// A helper of the test's own that builds a stub can throw it too, with its caller's line:
///
/// ```swift
/// func profileResponse(
///     for user: User,
///     sourceLocation: SourceLocation = #_sourceLocation
/// ) throws -> StubResponse {
///     do {
///         return .data(try JSONEncoder().encode(user))
///     } catch {
///         throw StubEncodingFailed(error, sourceLocation: sourceLocation)
///     }
/// }
/// ```
///
/// Conformances:
/// - `Error`, so a stub helper throws it; it stores only the encoder's error and a source
///   location, which are both `Sendable`.
/// - `CustomStringConvertible`, so a test that stops on it says which stub didn't encode and why.
public struct StubEncodingFailed: Error, CustomStringConvertible {
    /// The error the encoder threw.
    public let underlyingError: any Error

    /// The line of the test that wrote the stub, where the failure is reported.
    public let sourceLocation: SourceLocation

    /// The failure in words, such as "The stub response didn't encode: …".
    public var description: String {
        "The stub response didn't encode: \(underlyingError)"
    }

    /// Creates the error for `underlyingError`, reported at `sourceLocation`.
    public init(_ underlyingError: any Error, sourceLocation: SourceLocation = #_sourceLocation) {
        self.underlyingError = underlyingError
        self.sourceLocation = sourceLocation
    }
}

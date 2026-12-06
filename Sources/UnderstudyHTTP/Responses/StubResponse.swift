//
//  StubResponse.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// What a ``StubServer`` route answers a request with: a status, headers and a body, and an
/// optional delay on the server's clock.
///
/// ```swift
/// profileRoute.willReturn(try .json(User(name: "Ana")))
/// profileRoute.willReturn(.status(503).delayed(by: .seconds(2)))
/// ```
///
/// Every 3xx is served as a plain response: the stub never asks the session to follow a
/// redirect, so the code under test sees the status and its `Location` header on every platform.
///
/// Conformances:
/// - `Sendable`, so a route's spy can give it to the task that answers the request: it stores
///   only numbers, strings and bytes.
/// - `Equatable`, so a test can compare what a route was scripted to answer.
public struct StubResponse: Sendable, Equatable {
    /// The HTTP status code, such as 200.
    public let status: Int

    /// The response's headers.
    public let headers: [String: String]

    /// The response's body.
    public let body: Data

    /// How long the server waits, on its clock, before it answers; `nil` answers at once.
    public let delay: Duration?

    /// Creates a response with `status`, `headers` and `body`, answered after `delay`.
    public init(status: Int = 200, headers: [String: String] = [:], body: Data = Data(), delay: Duration? = nil) {
        self.status = status
        self.headers = headers
        self.body = body
        self.delay = delay
    }

    /// A response with `status` and nothing else, such as `.status(204)`.
    public static func status(_ status: Int) -> Self {
        Self(status: status)
    }

    /// A response with `body` as it is.
    public static func data(_ body: Data, status: Int = 200, headers: [String: String] = [:]) -> Self {
        Self(status: status, headers: headers, body: body)
    }

    /// A response with `value` encoded as JSON by `encoder`, and `Content-Type: application/json`.
    ///
    /// - Throws: ``StubEncodingFailed``, with the encoder's error and `sourceLocation`, when
    ///   `value` doesn't encode, such as a `Double.nan`. At the top of a test it stops the test at
    ///   this line; inside a route's answer, the ``StubServer`` fails the request with
    ///   `URLError(.badServerResponse)`, unless the code under test already cancelled it, and
    ///   either way reports it at `sourceLocation`.
    public static func json(
        _ value: some Encodable,
        status: Int = 200,
        encoder: JSONEncoder = JSONEncoder(),
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> Self {
        let body: Data
        do {
            body = try encoder.encode(value)
        } catch {
            throw StubEncodingFailed(error, sourceLocation: sourceLocation)
        }
        let headers = ["Content-Type": "application/json"]
        return Self(status: status, headers: headers, body: body)
    }

    /// A response with the JSON fixture file `name` from `bundle` as its body, byte for byte as
    /// the file holds it, and `Content-Type: application/json` unless `headers` names another.
    ///
    /// ```swift
    /// profileRoute.willReturn(try .fixture(named: "profile", in: .module))
    /// ```
    ///
    /// The file is found as `Fixture.data(named:in:)` in Understudy finds it: by its name
    /// without `.json`, in any folder of the test target's resources, so the model tests that
    /// decode the file with `Fixture.decode` and the network tests that serve it read one copy.
    ///
    /// - Parameters:
    ///   - name: The file's name without `.json`, such as `"profile"`, optionally after its
    ///     folders, such as `"v2/profile"`.
    ///   - bundle: The test target's bundle, `.module`.
    ///   - status: The HTTP status code.
    ///   - headers: Headers to add; a `Content-Type` among them, in any letter case, replaces the
    ///     JSON one.
    ///   - sourceLocation: Where an error from this call is reported: the caller's line.
    /// - Throws: `FixtureNotFound` or `FixtureNameAmbiguous` when the name finds no file or
    ///   several. At the top of a test it stops the test at this line; inside a route's answer,
    ///   the ``StubServer`` fails the request with `URLError(.badServerResponse)` and reports it at
    ///   `sourceLocation`, as it does ``StubEncodingFailed``.
    public static func fixture(
        named name: String,
        in bundle: Bundle,
        status: Int = 200,
        headers: [String: String] = [:],
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> Self {
        let body = try Fixture.data(named: name, in: bundle, sourceLocation: sourceLocation)
        let namesContentType = headers.keys.contains { headerName in
            headerName.caseInsensitiveCompare("Content-Type") == .orderedSame
        }
        let jsonHeader = namesContentType ? [:] : ["Content-Type": "application/json"]
        return Self(status: status, headers: headers.merging(jsonHeader) { given, _ in given }, body: body)
    }

    /// The same response, answered after `delay` on the server's clock.
    public func delayed(by delay: Duration) -> Self {
        Self(status: status, headers: headers, body: body, delay: delay)
    }
}

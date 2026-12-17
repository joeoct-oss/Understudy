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
/// A body can also come in parts, sent one after another, and the connection can fail after
/// them: see ``parts(_:status:headers:)``, ``lines(_:status:headers:)``,
/// ``serverSentEvents(_:status:headers:)`` and ``failing(with:)``. Or the test can send each part
/// while the code under test reads the body: see ``stream(_:status:headers:)``.
///
/// A 3xx is served as a plain response, so the code under test sees the status and its
/// `Location` header, unless the answer is a ``redirect(to:status:)``, which the session follows
/// to another route of the same server.
///
/// Conformances:
/// - `Sendable`, so a route's spy can give it to the task that answers the request: it stores
///   only numbers, strings, bytes, a `URLError` and a ``StubBodyStream``, which is `Sendable`.
/// - `Equatable`, so a test can compare what a route was scripted to answer: two responses are
///   equal when their parts, not only their joined bodies, are, and when they answer with the
///   same ``StubBodyStream``, if any.
public struct StubResponse: Sendable, Equatable {
    /// The HTTP status code, such as 200.
    public let status: Int

    /// The response's headers.
    public let headers: [String: String]

    /// The response's whole body: its parts, joined.
    public let body: Data

    /// The body as the server sends it, part by part, in order. A body given whole is one part.
    public let parts: [Data]

    /// The error the connection fails with once every part is sent, such as
    /// `URLError(.networkConnectionLost)`; `nil` ends the body normally.
    public let failure: URLError?

    /// The stream the test sends the body through, part by part, or `nil` when the body is
    /// known up front. With a stream, ``parts`` and ``body`` are empty.
    public let stream: StubBodyStream?

    /// How long the server waits, on its clock, before it answers; `nil` answers at once.
    public let delay: Duration?

    /// How long the server waits, on its clock, before each part of the body, once it has
    /// answered with the status and headers; `nil` sends the parts one after another at once.
    public let pace: Duration?

    /// Whether the session follows this answer to its `Location`, as a real server's redirect,
    /// rather than handing it to the code under test: `true` only for
    /// ``redirect(to:status:)`` with a status a session follows. Two answers that differ only
    /// here are not equal.
    public let followsRedirect: Bool

    /// Creates a response with `status`, `headers` and `body`, answered after `delay`.
    public init(status: Int = 200, headers: [String: String] = [:], body: Data = Data(), delay: Duration? = nil) {
        let wholeBody = [body]
        self.init(status: status, headers: headers, parts: wholeBody, failure: nil, stream: nil, delay: delay)
    }

    /// Creates a response with `status`, `headers` and its body in `parts` or sent through
    /// `stream`, failing with `failure` once they are sent, and answered after `delay`; the
    /// session follows it when `followsRedirect` is `true`.
    init(
        status: Int,
        headers: [String: String],
        parts: [Data],
        failure: URLError?,
        stream: StubBodyStream?,
        delay: Duration?,
        pace: Duration? = nil,
        followsRedirect: Bool = false
    ) {
        self.status = status
        self.headers = headers
        self.parts = parts
        body = parts.reduce(into: Data()) { joined, part in joined.append(part) }
        self.failure = failure
        self.stream = stream
        self.delay = delay
        self.pace = pace
        self.followsRedirect = followsRedirect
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
        let jsonHeader = ["Content-Type": "application/json"]
        return Self(status: status, headers: headers.addingMissing(jsonHeader), body: body)
    }

    /// The same response, answered after `delay` on the server's clock, counted from when the
    /// route gives it. A delay that runs past the request's timeout, also counted on the server's
    /// clock, fails the request with `URLError(.timedOut)` instead, as a real session does. A delay
    /// that ends at the very instant of the timeout may answer or time out.
    public func delayed(by delay: Duration) -> Self {
        Self(
            status: status,
            headers: headers,
            parts: parts,
            failure: failure,
            stream: stream,
            delay: delay,
            pace: pace,
            followsRedirect: followsRedirect
        )
    }
}

extension [String: String] {
    /// These headers, with each of `defaults` whose name, in any letter case, isn't among them.
    func addingMissing(_ defaults: [String: String]) -> Self {
        let missing = defaults.filter { defaultHeader in
            !keys.contains { headerName in
                headerName.caseInsensitiveCompare(defaultHeader.key) == .orderedSame
            }
        }
        return merging(missing) { given, _ in given }
    }
}

//
//  RecordedRequest.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A request the code under test sent to a ``StubServer``, as a route's spy keeps it: what a
/// `when:` condition reads to pick an answer, and what an `expect` checks.
///
/// ```swift
/// profileRoute.willReturn(.status(401), when: { request in request.bearerToken == "old" })
/// let sentBody = signUpRoute.lastCall?.decodedBody(as: SignUpForm.self)
/// ```
///
/// Conformances:
/// - `Sendable`, so a route's spy can hand it to a test from the task that answers the request:
///   it stores only strings, bytes and the body's JSON, which a lock guards.
/// - `CustomStringConvertible`, so a report names the request by its method and URL.
public struct RecordedRequest: Sendable, CustomStringConvertible {
    /// The request's method.
    public let method: HTTPMethod

    /// The request's whole URL, with its query.
    public let url: URL

    /// The request's headers, with their names as they were sent. On Linux, `URLRequest` itself
    /// changes the case of a name set with `setValue(_:forHTTPHeaderField:)`: `X-API-Key` is
    /// sent as `X-Api-Key`. ``header(_:)`` finds a header in any case.
    public let headers: [String: String]

    /// The request's body: empty when it has none.
    ///
    /// A body Apple's loading system sends as a stream is read in full. On Linux the body of
    /// `URLSession.upload(for:from:)` never reaches the stub, so it records as empty there.
    public let body: Data

    /// The body read as JSON, once for all the conditions that ask about this request.
    let jsonBody: JSONBody

    /// The method and the URL's shape, such as `GET https://api.example.com/…/…?page=…` for
    /// `/users/42?page=2`. Each part of the path is shown as `…`, only the names of query items
    /// are shown, and no user or password, since a report reaches everyone who reads the test
    /// results and a path or a query can carry a credential. ``url`` keeps the whole URL.
    public var description: String {
        let names = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) ?? []
        let query = names.isEmpty ? "" : "?" + names.map { name in "\(name)=…" }.joined(separator: "&")
        let port = url.port.map { number in ":\(number)" } ?? ""
        let path = url.path.split(separator: "/", omittingEmptySubsequences: false)
            .map { part in part.isEmpty ? "" : "…" }
            .joined(separator: "/")
        return "\(method) \(url.scheme ?? "")://\(url.host ?? "")\(port)\(path)\(query)"
    }

    /// Creates a recorded request, for a test that checks its own `when:` condition.
    public init(method: HTTPMethod, url: URL, headers: [String: String] = [:], body: Data = Data()) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        jsonBody = JSONBody(body)
    }

    /// Records `request` as the stub received it, reading its body from its stream when it has no
    /// `httpBody`. Throws `URLError(.requestBodyStreamExhausted)` when the stream fails, so a route
    /// never sees part of a body.
    init(_ request: URLRequest) throws {
        let noHeaders: [String: String] = [:]
        self.init(
            method: HTTPMethod(rawValue: request.httpMethod ?? "GET"),
            url: request.url ?? URL(fileURLWithPath: "/"),
            headers: request.allHTTPHeaderFields ?? noHeaders,
            body: try request.httpBody ?? request.httpBodyStream.map(Self.readAll) ?? Data()
        )
    }

    /// Every byte `stream` holds, read from its start. Throws when a read fails, since `-1` means
    /// a failure and only `0` means the end of the stream.
    private static func readAll(_ stream: InputStream) throws -> Data {
        stream.open()
        defer {
            stream.close()
        }
        // `var` because each read adds to it.
        var bytes = Data()
        // `var` because each read fills it.
        var buffer = [UInt8](repeating: 0, count: 4_096)
        // `var` because each read gives a new count.
        var readCount = stream.read(&buffer, maxLength: buffer.count)
        while readCount > 0 {
            bytes.append(contentsOf: buffer[..<readCount])
            readCount = stream.read(&buffer, maxLength: buffer.count)
        }
        guard readCount == 0 else {
            throw URLError(.requestBodyStreamExhausted)
        }
        return bytes
    }

    /// The value of the header `name`, in any case, such as `x-api-key` for `X-API-Key`; `nil`
    /// when the request has none.
    public func header(_ name: String) -> String? {
        let lowercasedName = name.lowercased()
        return headers.first { header in header.key.lowercased() == lowercasedName }?.value
    }

    /// The body decoded from JSON as `type`, or `nil` when it doesn't decode.
    public func decodedBody<Value: Decodable>(
        as type: Value.Type,
        using decoder: JSONDecoder = JSONDecoder()
    ) -> Value? {
        try? decoder.decode(type, from: body)
    }
}

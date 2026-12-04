//
//  Requests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A URL the tests write as a literal; a broken one fails the test.
func testURL(_ text: String) -> URL {
    URL(string: text) ?? URL(fileURLWithPath: "/broken")
}

/// What a session answered: the body, the status and the headers.
struct Reply {
    /// The body.
    let body: Data
    /// The status code, or 0 when the answer wasn't HTTP.
    let status: Int
    /// The headers.
    let headers: [String: String]
}

/// What `session` answers for a request to `address`.
func fetch(
    _ address: String,
    through session: URLSession,
    method: String = "GET",
    headers: [String: String] = [:],
    body: Data? = nil
) async throws -> Reply {
    // `var` because the method, body and headers are set after it is made.
    var request = URLRequest(url: testURL(address))
    request.httpMethod = method
    request.httpBody = body
    for (name, value) in headers {
        request.setValue(value, forHTTPHeaderField: name)
    }
    let (data, response) = try await session.data(for: request)
    let reply = response as? HTTPURLResponse
    let replyHeaders = (reply?.allHeaderFields as? [String: String]) ?? [:]
    return Reply(body: data, status: reply?.statusCode ?? 0, headers: replyHeaders)
}

/// The `StubEncodingFailed` `makeStub` throws, or `nil` when it throws none or another error.
func encodingFailure<Stub>(of makeStub: () throws -> Stub) -> StubEncodingFailed? {
    do {
        _ = try makeStub()
        return nil
    } catch {
        return error as? StubEncodingFailed
    }
}

/// The `URLError` a request to `address` fails with, or `nil` when it doesn't fail with one.
func fetchError(_ address: String, through session: URLSession) async -> URLError? {
    do {
        _ = try await fetch(address, through: session)
        return nil
    } catch {
        return error as? URLError
    }
}

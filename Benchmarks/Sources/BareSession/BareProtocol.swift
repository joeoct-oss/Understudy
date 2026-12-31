//
//  BareProtocol.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The least a `URLProtocol` can do: it answers every request at once with the same bytes. Work
/// sent through it costs what `URLSession` itself costs, which no change to the stub server can
/// cut.
package final class BareProtocol: URLProtocol {
    /// The header of the request that names how many bytes the answer holds, 40 when it is missing.
    package static let sizeHeader = "Bare-Size"

    /// The header of the request that names how many parts the answer comes in, one when missing.
    package static let partsHeader = "Bare-Parts"

    /// A session whose requests this class answers.
    package static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Self.self]
        return URLSession(configuration: configuration)
    }

    /// `request` with an answer of `size` bytes in `parts` parts.
    package static func asking(_ request: URLRequest, size: Int, parts: Int = 1) -> URLRequest {
        // `var` because it gains the two headers.
        var sized = request
        sized.setValue(String(size), forHTTPHeaderField: sizeHeader)
        sized.setValue(String(parts), forHTTPHeaderField: partsHeader)
        return sized
    }

    /// Takes every request.
    override package static func canInit(with _: URLRequest) -> Bool {
        true
    }

    /// The request as it came.
    override package static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    /// Answers at once.
    override package func startLoading() {
        let size = number(in: Self.sizeHeader) ?? 40
        let parts = number(in: Self.partsHeader) ?? 1
        guard let url = request.url,
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [:])
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let part = Data(count: size / parts)
        for _ in 0..<parts {
            client?.urlProtocol(self, didLoad: part)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    /// Does nothing: the answer is whole before the session could stop it.
    override package func stopLoading() { }

    /// The number the request's header `name` holds.
    private func number(in name: String) -> Int? {
        request.value(forHTTPHeaderField: name).flatMap { text in Int(text) }
    }
}

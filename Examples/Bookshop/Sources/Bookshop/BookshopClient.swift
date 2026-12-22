//
//  BookshopClient.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Why the shop's server gave no books.
///
/// Conformances:
/// - `Error`, so the client throws it.
/// - `Equatable`, so a caller can tell one status from another.
public enum BookshopError: Error, Equatable {
    /// The server is busy, even after the last try.
    case busy
    /// A status the app doesn't know.
    case unexpectedStatus(Int)
}

/// Searches the shop's server, and tries again when it is busy.
///
/// Conformances:
/// - `BookSearch`, so the search screen can use it.
public struct BookshopClient: BookSearch {
    private let address: URL
    private let session: URLSession
    private let clock: any Clock<Duration>
    private let tries = 3

    /// Makes a client for the server at `address`.
    public init(
        address: URL,
        session: URLSession,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.address = address
        self.session = session
        self.clock = clock
    }

    /// The books that match the text. Waits 1 second after the first busy answer and 2 after
    /// the second, then gives up.
    public func books(matching text: String) async throws -> [Book] {
        for attempt in 1..<tries {
            do {
                return try await search(for: text)
            } catch BookshopError.busy {
                try await clock.sleep(for: .seconds(attempt))
            }
        }
        return try await search(for: text)
    }

    private func search(for text: String) async throws -> [Book] {
        let query = [URLQueryItem(name: "search", value: text)]
        let search = address.appending(path: "books").appending(queryItems: query)
        let (body, response) = try await session.data(from: search)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200:
            return try decodeBooks(from: body)
        case 503:
            throw BookshopError.busy
        default:
            throw BookshopError.unexpectedStatus(status)
        }
    }

    // The server writes its keys as `price_in_cents`.
    private func decodeBooks(from body: Data) throws -> [Book] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode([Book].self, from: body)
    }
}

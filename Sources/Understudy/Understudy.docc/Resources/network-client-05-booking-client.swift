//
//  network-client-05-booking-client.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// Asks the restaurant's server for tables.
public struct BookingClient {
    private let address: URL
    private let token: String
    private let session: URLSession

    /// Makes a client for the signed-in guest.
    public init(address: URL, token: String, session: URLSession) {
        self.address = address
        self.token = token
        self.session = session
    }

    /// The bookings for tonight.
    public func bookings() async throws -> [Booking] {
        let body = try await send(URLRequest(url: address))
        return try JSONDecoder().decode([Booking].self, from: body)
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (body, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if let error = BookingError.forStatus(status) {
            throw error
        }
        return body
    }

    /// Books a table for tonight.
    public func book(_ booking: Booking) async throws {
        // `var` because its parts are set one by one.
        var request = URLRequest(url: address)
        request.httpMethod = "POST"
        request.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )
        request.httpBody = try JSONEncoder().encode(booking)
        _ = try await send(request)
    }
}

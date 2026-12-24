//
//  network-client-02-booking.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A table someone booked.
///
/// Conformances:
/// - `Codable`, because the server sends
///   and takes it as JSON.
/// - `Equatable`, so two can be compared.
/// - `Sendable`, so it crosses to other tasks.
public struct Booking: Codable, Equatable, Sendable {
    /// Who booked it.
    public let name: String
    /// How many guests come.
    public let guests: Int

    /// Makes a booking.
    public init(name: String, guests: Int) {
        self.name = name
        self.guests = guests
    }
}

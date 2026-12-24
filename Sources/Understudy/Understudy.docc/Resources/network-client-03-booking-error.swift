//
//  network-client-03-booking-error.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Why the server said no.
///
/// Conformances:
/// - `Error`, so the client throws it.
public enum BookingError: Error {
    /// No table is big enough.
    case full
    /// The guest must sign in again.
    case signedOut
    /// The server can't answer now.
    case unavailable

    /// The error a status stands for,
    /// or `nil` when the request worked.
    static func forStatus(_ status: Int?) -> BookingError? {
        switch status {
        case 200:
            return nil
        case 401:
            return .signedOut
        case 409:
            return .full
        default:
            return .unavailable
        }
    }
}

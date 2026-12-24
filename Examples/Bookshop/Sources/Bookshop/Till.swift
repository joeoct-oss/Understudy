//
//  Till.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Takes the money.
///
/// Requirements:
/// - `Sendable`, because paying doesn't block the app.
public protocol Till: Sendable {
    /// Charges the reader, and returns the receipt's number.
    func charge(cents: Int) async throws(PaymentError) -> String
}

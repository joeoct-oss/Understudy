//
//  PaymentError.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Why a payment failed.
///
/// Conformances:
/// - `Error`, so the till throws it.
public enum PaymentError: Error {
    /// The bank said no.
    case declined
}

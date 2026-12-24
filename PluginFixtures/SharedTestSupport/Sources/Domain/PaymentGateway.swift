//
//  PaymentGateway.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Charges a card.
public protocol PaymentGateway: Sendable {
    /// Charges `cents`, and gives the receipt's number.
    func charge(cents: Int) async throws -> String
}

/// Pays for a basket through a gateway.
public struct Checkout: Sendable {
    let gateway: any PaymentGateway

    /// A checkout that pays through `gateway`.
    public init(gateway: any PaymentGateway) {
        self.gateway = gateway
    }

    /// Pays `cents`, and gives the receipt's number.
    public func pay(cents: Int) async throws -> String {
        try await gateway.charge(cents: cents)
    }
}

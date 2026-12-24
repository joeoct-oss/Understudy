//
//  Book.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySamples

/// A book the shop sells.
///
/// Conformances:
/// - `Codable`, because the shop's server sends it as JSON.
/// - `Equatable`, so two books can be compared.
/// - `Sendable`, so the search can hand it to the screen.
@Sample
public struct Book: Codable, Equatable, Sendable {
    /// The book's number in the shop.
    public let id: Int
    /// The title on the cover.
    public let title: String
    /// Who wrote it.
    public let author: String
    /// The price, in cents.
    @SampleDefault(1_000)
    public let priceInCents: Int
}

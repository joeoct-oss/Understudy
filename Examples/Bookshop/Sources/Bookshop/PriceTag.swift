//
//  PriceTag.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Writes prices the way the reader wants them.
public struct PriceTag {
    private let settings: any Settings

    /// Makes a price tag that follows the settings.
    public init(settings: any Settings) {
        self.settings = settings
    }

    /// The price, such as "€12.05", or "-€12.05" for money given back.
    public func text(for book: Book) -> String {
        let sign = book.priceInCents < 0 ? "-" : ""
        let price = book.priceInCents.magnitude
        let cents = price % 100
        let paddedCents = cents < 10 ? "0\(cents)" : "\(cents)"
        return "\(sign)\(settings.currency)\(price / 100).\(paddedCents)"
    }

    /// Changes the currency for the whole app.
    public func use(currency: String) {
        guard currency != settings.currency else {
            return
        }
        settings.currency = currency
    }
}

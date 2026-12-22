//
//  PriceTag.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// What the reader chose in the settings.
public protocol Settings: AnyObject {
    /// The currency's sign, such as "€".
    var currency: String { get set }
}

/// Writes prices the way the reader wants them.
public struct PriceTag {
    private let settings: any Settings

    /// Makes a price tag that follows the settings.
    public init(settings: any Settings) {
        self.settings = settings
    }

    /// The price, such as "€12.05".
    public func text(for book: Book) -> String {
        let whole = book.priceInCents / 100
        let cents = book.priceInCents % 100
        let paddedCents = cents < 10 ? "0\(cents)" : "\(cents)"
        return "\(settings.currency)\(whole).\(paddedCents)"
    }

    /// Changes the currency for the whole app.
    public func use(currency: String) {
        guard currency != settings.currency else {
            return
        }
        settings.currency = currency
    }
}

//
//  PriceTagTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Testing
import Understudy

/// The price tag's promises: it writes the reader's currency, and saves a change only when there
/// is one.
@Suite("Price tags")
struct PriceTagTests {
    let settings: SpySettings
    let priceTag: PriceTag

    init() {
        settings = SpySettings()
        priceTag = PriceTag(settings: settings)
    }

    @Test(
        "Cents always have two digits",
        arguments: [
            (cents: 905, expectedText: "$9.05"),
            (cents: 1_850, expectedText: "$18.50"),
            (cents: 5, expectedText: "$0.05"),
            (cents: -5, expectedText: "-$0.05"),
        ]
    )
    func padsTheCents(cents: Int, expectedText: String) {
        let text = priceTag.text(for: .sample(priceInCents: cents))

        #expect(text == expectedText)
    }

    @Test("A new currency is saved once, and used from then on")
    func savesANewCurrency() {
        priceTag.use(currency: "€")
        priceTag.use(currency: "€")

        let expectedSets = ["€"]
        #expect(settings.currencySpy.sets == expectedSets)
        #expect(priceTag.text(for: .sample(priceInCents: 905)) == "€9.05")
    }
}

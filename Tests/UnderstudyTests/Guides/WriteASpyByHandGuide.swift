//
//  WriteASpyByHandGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The example of the "Write a spy by hand" article, as the article shows it.
@Suite("Guide: write a spy by hand")
struct WriteASpyByHandGuide {
    @Test("A spy written by hand records and answers as a macro's would")
    func handWrittenSpyRecordsAndAnswers() {
        let catalog = SpyCatalog()
        catalog.productSpy.willReturn(Product(name: "Lamp"))

        #expect(catalog.product(id: 4)?.name == "Lamp")
        #expect(catalog.productSpy.lastCall == 4)
    }
}

/// A product in the shop.
///
/// Conformances:
/// - `Sendable`, so a spy can keep it as an answer.
private struct Product: Sendable {
    /// The product's name.
    let name: String
}

/// Where the app looks products up.
private protocol Catalog {
    func product(id productID: Int) -> Product?
}

/// A catalog double written by hand, with no macro.
///
/// Conformances:
/// - `Catalog`, so it stands in for the real catalog.
private final class SpyCatalog: Catalog {
    let productSpy: Spy<Int, Product?>

    init() {
        productSpy = Spy<Int, Product?>(returning: nil)
    }

    func product(id productID: Int) -> Product? {
        productSpy(productID)
    }
}

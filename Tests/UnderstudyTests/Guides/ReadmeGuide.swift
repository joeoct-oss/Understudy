//
//  ReadmeGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// What the README's shop sells.
private struct Product {
    static let apple = Self(name: "Apple")

    let name: String
}

/// Where the README's screen finds its product.
private protocol Catalog {
    func product(id productID: Int) -> Product?
}

/// The README's screen, which shows the name of the product it was opened with.
private struct ProductScreen {
    let title: String

    init(id productID: Int, catalog: any Catalog) {
        title = catalog.product(id: productID)?.name ?? "Not found"
    }
}

// The README's double and its test, as the README shows them: the test stands on its own there,
// so it is in no suite here.

@GenerateSpies
private final class SpyCatalog: Catalog {
    @Spied func product(id productID: Int) -> Product?
}

@Test("The screen shows the product it was opened with")
func showsTheProductItWasOpenedWith() {
    let catalog = SpyCatalog()
    catalog.productSpy.willReturn(.apple)

    let screen = ProductScreen(id: 7, catalog: catalog)

    let expectedIDs = [7]
    #expect(screen.title == "Apple")
    #expect(catalog.productSpy.calls == expectedIDs)
}

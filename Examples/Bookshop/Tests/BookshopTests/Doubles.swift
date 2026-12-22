//
//  Doubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Understudy

/// A search the tests answer.
///
/// Conformances:
/// - `BookSearch`, so a test passes it to the screen in place of the shop's client.
@GenerateSpies
final class SpySearch: BookSearch {
    @Spied func books(matching text: String) async throws -> [Book]
}

/// A till that takes no money.
///
/// Conformances:
/// - `Till`, so a test passes it to the checkout in place of the bank.
@GenerateSpies
final class SpyTill: Till {
    @Spied func charge(cents: Int) async throws(PaymentError) -> String
}

/// A shelf that only remembers what it was asked to keep.
///
/// Conformances:
/// - `Shelf`, so a test passes it to the checkout in place of the reader's library.
@GenerateSpies
final class SpyShelf: Shelf {
    @Spied func add(_ books: [Book], receipt: String)
}

/// Analytics that send nothing.
///
/// Conformances:
/// - `Analytics`, so a test passes it to the checkout in place of the real service.
@GenerateSpies
final class SpyAnalytics: Analytics {
    @Spied func track(_ event: String)
}

/// Settings that live as long as one test.
///
/// Conformances:
/// - `Settings`, so a test passes it to the price tag in place of the stored settings.
@GenerateSpies
final class SpySettings: Settings {
    // `var` because the app changes the currency.
    @SpiedProperty var currency: String = "$"
}

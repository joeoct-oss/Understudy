//
//  SpySettings.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Understudy

/// Settings that live as long as one test.
///
/// Conformances:
/// - `Settings`, so a test passes it to the price tag in place of the stored settings.
@GenerateSpies
final class SpySettings: Settings {
    // `var` because the app changes the currency.
    @SpiedProperty var currency: String = "$"
}

//
//  SpyTill.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Understudy

/// A till that takes no money.
///
/// Conformances:
/// - `Till`, so a test passes it to the checkout in place of the bank.
@GenerateSpies
final class SpyTill: Till {
    @Spied func charge(cents: Int) async throws(PaymentError) -> String
}

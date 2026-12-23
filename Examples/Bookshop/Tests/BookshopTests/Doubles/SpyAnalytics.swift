//
//  SpyAnalytics.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Understudy

/// Analytics that send nothing.
///
/// Conformances:
/// - `Analytics`, so a test passes it to the checkout in place of the real service.
@GenerateSpies
final class SpyAnalytics: Analytics {
    @Spied func track(_ event: String)
}

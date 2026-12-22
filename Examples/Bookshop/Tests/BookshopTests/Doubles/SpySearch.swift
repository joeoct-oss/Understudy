//
//  SpySearch.swift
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

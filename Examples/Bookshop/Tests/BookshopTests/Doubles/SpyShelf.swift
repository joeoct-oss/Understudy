//
//  SpyShelf.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Bookshop
import Understudy

/// A shelf that only remembers what it was asked to keep.
///
/// Conformances:
/// - `Shelf`, so a test passes it to the checkout in place of the reader's library.
@GenerateSpies
final class SpyShelf: Shelf {
    @Spied func add(_ books: [Book], receipt: String)
}

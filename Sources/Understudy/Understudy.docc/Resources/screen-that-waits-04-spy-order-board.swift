//
//  screen-that-waits-04-spy-order-board.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Understudy

/// The board the tests give the screen.
///
/// Conformances:
/// - `OrderBoard`, so a test passes it
///   in place of the real board.
@GenerateSpies
final class SpyOrderBoard: OrderBoard {
    @Spied func status(ofOrder number: Int) async throws -> String
}

//
//  answers-and-calls-03-doubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Understudy

/// The kitchen the tests give the waiter.
///
/// Conformances:
/// - `Kitchen`, so a test passes it
///   in place of the real kitchen.
@GenerateSpies
final class SpyKitchen: Kitchen {
    @Spied func cook(_ dish: String) throws -> Int
}

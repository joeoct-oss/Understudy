//
//  SpiedMembers.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// A protocol whose double is written by hand.
protocol Mailbox {
    var owner: String { get set }

    static func count() -> Int

    func send(_ letter: String) throws
    func fetch(limit: Int) async throws -> [String]
}

/// Its double, a class with a macro on each member.
@GenerateSpies
final class SpyMailbox: Mailbox {
    @SpiedProperty var owner: String

    @Spied static func count() -> Int

    @Spied func send(_ letter: String) throws
    @Spied func fetch(limit: Int) async throws -> [String]
}

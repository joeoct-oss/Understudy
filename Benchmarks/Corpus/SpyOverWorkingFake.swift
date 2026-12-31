//
//  SpyOverWorkingFake.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// A protocol whose double can pass a call on to a working fake.
protocol Storage {
    var name: String { get set }

    func load(_ key: String) -> Int?
    func save(_ value: Int, for key: String) async throws
}

/// Its double, a class in front of the fake.
@GenerateSpies(
    forwardingTo: (any Storage).self
)
final class SpyStorage: Storage {
    @SpiedProperty var name: String

    @Spied func load(_ key: String) -> Int?
    @Spied func save(_ value: Int, for key: String) async throws
}

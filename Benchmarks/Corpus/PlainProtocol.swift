//
//  PlainProtocol.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// The requirements a double most often has: the shape scripts/benchmark.sh builds 100 of.
@GenerateSpies
protocol PlainService {
    var name: String { get }
    var isEnabled: Bool { get set }

    static func make() -> Int

    func load(id: Int) -> String?
    func save(_ value: String, force: Bool) throws
    func fetch(page: Int) async throws -> [Int]
    func refresh() async
    func count(of name: String) -> Int
    func remove(ids: [Int]) -> Bool

    subscript(index: Int) -> Double { get }
}

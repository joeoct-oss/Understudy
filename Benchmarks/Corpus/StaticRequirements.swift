//
//  StaticRequirements.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// Static requirements of every kind.
@GenerateSpies
protocol Toolbox {
    static var limit: Int { get set }
    static var unit: String { get }

    static func length(of name: String) throws -> Int
    static func fetch(_ name: String) async throws -> String
    static func first<Item: Equatable & Sendable>(of items: [Item]) -> Item?
}

//
//  NestedGenerics.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// Generic parameters inside a `Result`, a tuple, a closure and a collection.
@GenerateSpies
protocol Loader {
    func finish<Value: Decodable>(_ result: Result<Value, any Error>, for key: String)
    func rank<Item: Hashable>(_ entry: (item: Item, score: Int)) -> (item: Item, score: Int)
    func transform<Input, Output>(_ input: Input, with change: @escaping (Input) -> Output) -> Output
    func observe<Value: Sendable>(_ key: String, change: @escaping (Value) -> Void)
    func collect<Value: Hashable>(_ values: [String: [Value]]) -> Set<Value>
}

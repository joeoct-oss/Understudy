//
//  AcceptedTupleDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every place a tuple with a generic parameter in it can stand that the macros must accept, on
/// protocols, classes and actors. `GenericTupleTests` builds each one.
extension ExpansionTests {
    static let tuplesAccepted: [Accepted] = [
        Accepted(
            name: "tuples with a generic parameter, taken, answered, inout and in every container",
            source: """
                @GenerateSpies
                protocol Board {
                    func pair<Value>(_ both: (Value, Int))
                    func rank<Item: Hashable>(_ entry: (item: Item, score: Int)) -> (item: Item, score: Int)
                    func best<Item: Hashable, Key>(for key: Key) async throws -> (key: Key, item: Item)?
                    func note<Value>(_ entry: @autoclosure () throws -> (Value, count: Int)) rethrows
                    func sort<Item: Hashable>(
                        _ rows: [(item: Item, score: Int)],
                        last: ((Item?, [Item]), kind: Item.Type)?,
                        named: Result<(Item, Set<Item>), any Error>
                    ) -> [String: (Item, [Item])]
                    func file<Item: Hashable>(
                        _ entry: (kept: [String: Item], last: Result<Item, any Error>)
                    ) -> (kept: [String: Item], last: Result<Item, any Error>)
                    func swap<First, Second>(_ both: inout (First, Second), _ single: inout (First))
                    func wrap<Value>(_ single: (_: Value)) -> (_: Value, count: Int)
                }

                @GenerateSpies
                final class SpyBoard: Board {
                    @Spied func pair<Value>(_ both: (Value, Int))
                    @Spied func rank<Item: Hashable>(_ entry: (item: Item, score: Int)) -> (item: Item, score: Int)
                    @Spied func best<Item: Hashable, Key>(for key: Key) async throws -> (key: Key, item: Item)?
                    @Spied func note<Value>(_ entry: @autoclosure () throws -> (Value, count: Int)) rethrows
                    @Spied func sort<Item: Hashable>(
                        _ rows: [(item: Item, score: Int)],
                        last: ((Item?, [Item]), kind: Item.Type)?,
                        named: Result<(Item, Set<Item>), any Error>
                    ) -> [String: (Item, [Item])]
                    @Spied func file<Item: Hashable>(
                        _ entry: (kept: [String: Item], last: Result<Item, any Error>)
                    ) -> (kept: [String: Item], last: Result<Item, any Error>)
                    @Spied func swap<First, Second>(_ both: inout (First, Second), _ single: inout (First))
                    @Spied func wrap<Value>(_ single: (_: Value)) -> (_: Value, count: Int)
                }

                @GenerateSpies
                actor SpyVault {
                    @Spied func open<Value: Sendable>(_ key: (Value, Int)) async -> (Value, Int)
                }
                """
        )
    ]
}

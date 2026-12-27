//
//  AcceptedClosureDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every closure with a generic parameter in it that the macros must accept, on protocols, classes
/// and actors. `GenericClosureTests` builds each one.
extension ExpansionTests {
    static let closuresAccepted: [Accepted] = [
        Accepted(
            name: "a handler over a generic parameter, taken as an autoclosure, beside an init",
            source: """
                @GenerateSpies
                protocol Uploader {
                    init(name: String)

                    func later<Value>(_ handler: @autoclosure () -> (Value) -> Void)
                }
                """
        ),
        Accepted(
            name: "closures over a generic parameter, with every effect and in every container",
            source: """
                @GenerateSpies
                protocol Loader {
                    func load<Value: Decodable & Sendable>(
                        _ key: String,
                        completion: @escaping @Sendable (Result<Value, any Error>) -> Void
                    )
                    func watch<Value>(_ onChange: ((Value, _ count: Int) -> Void)?, _ onEnd: (() -> Void)?)
                    func fill<Value>(_ make: @escaping (_ size: Int) -> Value) -> Value
                    func refresh<Value: Sendable>(
                        _ fetch: @escaping @Sendable (Value) async throws -> (Value, Int)
                    ) async
                    func parse<Value>(_ read: @escaping (Value) throws(LoadError) -> [Value]?)
                    func show<Value: Sendable>(_ render: @escaping @MainActor @Sendable (Value) -> Void)
                    func chain<Value>(_ steps: (Value) -> Void..., named: [String: (Value.Type) -> Void])
                    func later<Value>(_ handler: @autoclosure () -> (Value) -> Void)
                    func gather<Value: Hashable>(
                        _ receive: @escaping (
                            Value?, [Value], (first: Value, named: [String: Value]), Set<Value>
                        ) -> Void,
                        later: Result<(Value) -> Void, any Error>
                    )
                    func finish<Value: Sendable>(_ steps: (show: (Value) -> Void, done: @Sendable (Value) -> Void))
                    static func prepare<Value: Sendable>(_ done: @escaping @Sendable (Value) -> Void)
                    static func finishLater<Value: Sendable>(_ handler: @autoclosure () -> @Sendable (Value) -> Void)
                }

                @GenerateSpies
                final class SpyLoader: Loader {
                    @Spied func load<Value: Decodable & Sendable>(
                        _ key: String,
                        completion: @escaping @Sendable (Result<Value, any Error>) -> Void
                    )
                    @Spied func watch<Value>(_ onChange: ((Value, _ count: Int) -> Void)?, _ onEnd: (() -> Void)?)
                    @Spied func fill<Value>(_ make: @escaping (_ size: Int) -> Value) -> Value
                    @Spied func refresh<Value: Sendable>(
                        _ fetch: @escaping @Sendable (Value) async throws -> (Value, Int)
                    ) async
                    @Spied func parse<Value>(_ read: @escaping (Value) throws(LoadError) -> [Value]?)
                    @Spied func show<Value: Sendable>(_ render: @escaping @MainActor @Sendable (Value) -> Void)
                    @Spied func chain<Value>(_ steps: (Value) -> Void..., named: [String: (Value.Type) -> Void])
                    @Spied func later<Value>(_ handler: @autoclosure () -> (Value) -> Void)
                    @Spied func gather<Value: Hashable>(
                        _ receive: @escaping (
                            Value?, [Value], (first: Value, named: [String: Value]), Set<Value>
                        ) -> Void,
                        later: Result<(Value) -> Void, any Error>
                    )
                    @Spied func finish<Value: Sendable>(
                        _ steps: (show: (Value) -> Void, done: @Sendable (Value) -> Void)
                    )
                    @Spied static func prepare<Value: Sendable>(_ done: @escaping @Sendable (Value) -> Void)
                    @Spied static func finishLater<Value: Sendable>(
                        _ handler: @autoclosure () -> @Sendable (Value) -> Void
                    )
                }

                @GenerateSpies
                actor SpyVault {
                    @Spied func open<Value: Sendable>(completion: @escaping @Sendable (Value) -> Void)
                }
                """
        ),
        Accepted(
            name: "a closure over a generic parameter, in each way it can be written",
            source: """
                @GenerateSpies
                protocol Switchboard {
                    func tap<Value>(_ show: @escaping ((Value) -> Void), _ done: @escaping (_: (Value) -> Void))
                    func offer<Value>(_ __understudy_argument0: @escaping (Value) -> Void)
                    func hand<Value>(_ `__understudy_argument0`: @escaping (Value) -> Void)
                    func collect<Value>(_ steps: [(Value) -> Void])
                    func pack<Value: Hashable>(
                        _ list: @escaping () -> [Value],
                        _ named: @escaping () -> [String: Value],
                        _ unique: @escaping () -> Set<Value>,
                        _ result: @escaping () -> Result<Value, any Error>
                    )
                    func visit<Value>(_ values: [Value], _ body: (Value) throws -> Void) rethrows
                }

                @GenerateSpies
                final class SpySwitchboard: Switchboard {
                    @Spied func tap<Value>(_ show: @escaping ((Value) -> Void), _ done: @escaping (_: (Value) -> Void))
                    @Spied func offer<Value>(_ __understudy_argument0: @escaping (Value) -> Void)
                    @Spied func hand<Value>(_ `__understudy_argument0`: @escaping (Value) -> Void)
                    @Spied func collect<Value>(_ steps: [(Value) -> Void])
                    @Spied func pack<Value: Hashable>(
                        _ list: @escaping () -> [Value],
                        _ named: @escaping () -> [String: Value],
                        _ unique: @escaping () -> Set<Value>,
                        _ result: @escaping () -> Result<Value, any Error>
                    )
                    @Spied func visit<Value>(_ values: [Value], _ body: (Value) throws -> Void) rethrows
                }
                """
        ),
    ]
}

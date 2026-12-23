//
//  AcceptedInoutDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of `inout` parameter the macros must accept, on protocols, actor protocols, classes
/// and actors. `InoutParameterTests` builds each one.
extension ExpansionTests {
    static let inoutAccepted: [Accepted] = [
        Accepted(
            name: "inout parameters: alone, among others, optional, a closure, static, throwing and async",
            source: """
                @GenerateSpies
                protocol Editor {
                    func normalize(_ text: inout String)
                    func merge(_ first: inout [Int], limit: Int, into second: inout Int) -> Bool
                    func fill(_ name: inout String!)
                    func wrap(_ action: inout @Sendable () -> Int)
                    func parse(_ text: inout String) throws -> String
                    func trim(_ text: inout String, to length: Int) throws(EditError)
                    func fetch(_ text: inout String) async
                    func sync(_ text: inout String, page: Int) async throws -> Int
                    func run(_ work: () throws -> Void, _ body: inout () throws -> Void) rethrows
                    func retry(_ body: inout () throws -> Void) rethrows
                    static func tidy(_ text: inout String)
                }

                @GenerateSpies
                final class SpyEditor: Editor {
                    @Spied func normalize(_ text: inout String)
                    @Spied func merge(_ first: inout [Int], limit: Int, into second: inout Int) -> Bool
                    @Spied func fill(_ name: inout String!)
                    @Spied func wrap(_ action: inout @Sendable () -> Int)
                    @Spied func parse(_ text: inout String) throws -> String
                    @Spied func trim(_ text: inout String, to length: Int) throws(EditError)
                    @Spied func fetch(_ text: inout String) async
                    @Spied func sync(_ text: inout String, page: Int) async throws -> Int
                    @Spied func run(_ work: () throws -> Void, _ body: inout () throws -> Void) rethrows
                    @Spied func retry(_ body: inout () throws -> Void) rethrows
                    @Spied static func tidy(_ text: inout String)
                }
                """
        ),
        Accepted(
            name: "inout parameters named like the body's own variables",
            source: """
                @GenerateSpies
                protocol Trader {
                    func trade<Value>(_ __understudy_input: inout Int, for __understudy_written: inout Value)
                }

                @GenerateSpies
                final class SpyTrader: Trader {
                    @Spied func trade<Value>(_ __understudy_input: inout Int, for __understudy_written: inout Value)
                }
                """
        ),
        Accepted(
            name: "inout generic parameters, alone and in every container a spy records",
            source: """
                @GenerateSpies
                protocol Shelf {
                    func swap<Value>(_ value: inout Value)
                    func label<Item: Tag>(_ item: inout Item, count: Int) -> Item
                    func refill<Item: Tag & Hashable>(
                        _ list: inout [Item],
                        _ spare: inout Item?,
                        _ named: inout [String: Item],
                        _ unique: inout Set<Item>,
                        as kind: inout Item.Type
                    )
                }

                @GenerateSpies
                final class SpyShelf: Shelf {
                    @Spied func swap<Value>(_ value: inout Value)
                    @Spied func label<Item: Tag>(_ item: inout Item, count: Int) -> Item
                    @Spied func refill<Item: Tag & Hashable>(
                        _ list: inout [Item],
                        _ spare: inout Item?,
                        _ named: inout [String: Item],
                        _ unique: inout Set<Item>,
                        as kind: inout Item.Type
                    )
                }

                @GenerateSpies
                protocol Crate {
                    func pack<Value, Item: Wrapped<Value>>(_ items: inout Set<Item>, with value: Value)
                }
                """
        ),
        Accepted(
            name: "inout parameters on an actor, under a global actor, in an init and in a static hash(into:)",
            source: """
                @GenerateSpies
                protocol Vault: Actor {
                    func seal(_ text: inout String)
                    func open(_ text: inout String, code: Int) async
                }

                @GenerateSpies
                actor SpyVault: Vault {
                    @Spied func seal(_ text: inout String)
                    @Spied func open(_ text: inout String, code: Int) async
                }

                @MainActor
                @GenerateSpies
                protocol Poster {
                    func layout(_ width: inout Int)
                }

                @GenerateSpies
                protocol Digest: Hashable {
                    static func hash(into hasher: inout Hasher)
                }

                @GenerateSpies
                protocol Message {
                    init(reading text: inout String)
                    init(reading text: inout String, limit: Int) throws(EditError)
                    init?(skipping text: inout String) async
                }
                """
        ),
    ]
}

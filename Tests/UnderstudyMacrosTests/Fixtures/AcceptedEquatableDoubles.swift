//
//  AcceptedEquatableDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of `Equatable` or `Hashable` protocol the macros must accept: with and without
/// their module, restating `==` or `hash(into:)`, with a spied parent or a `Hashable` one, on
/// actors and global actors, and generic.
extension ExpansionTests {
    static let equatableAccepted: [Accepted] = [
        Accepted(
            name: "a protocol that inherits Equatable and Hashable, with and without their module",
            source: """
                @GenerateSpies
                protocol Price: Equatable, Swift.Hashable, Swift.Equatable, Hashable {
                    func amount() -> Int
                }
                """
        ),
        Accepted(
            name: "a Hashable protocol that restates == and hash(into:)",
            source: """
                @GenerateSpies
                protocol Ledgerbook: Hashable {
                    static func == (left: Self, right: Self) -> Bool
                    func hash(into hasher: inout Hasher)
                    func total() -> Int
                }
                """
        ),
        Accepted(
            name: "a Hashable protocol that restates == with borrowed operands and hash(into:) returning Void",
            source: """
                @GenerateSpies
                protocol Daybook: Hashable {
                    static func == (left: borrowing Self, right: borrowing Self) -> Bool
                    func hash(into hasher: inout Swift.Hasher) -> ()
                    func total() -> Int
                }
                """
        ),
        Accepted(
            name: "a Hashable protocol with its own hash(into:) overload",
            source: """
                @GenerateSpies
                protocol Tagline: Hashable {
                    func hash(into prefix: String) -> Int
                }
                """
        ),
        Accepted(
            name: "a generic spy of a Hashable protocol under a global actor",
            source: """
                @GenerateSpies
                @MainActor
                public protocol Shelf: Hashable, Identifiable {
                    associatedtype Item
                    func first() -> Item?
                }
                """
        ),
        Accepted(
            name: "an Equatable protocol that restates ==",
            source: """
                @GenerateSpies
                protocol Quote: Equatable {
                    static func == (left: Self, right: Self) -> Bool
                    func amount() -> Int
                }
                """
        ),
        Accepted(
            name: "a protocol that inherits Swift.Equatable and Swift.Hashable alone",
            source: """
                @GenerateSpies
                protocol Receipt: Swift.Equatable, Swift.Hashable {
                    func total() -> Int
                }
                """
        ),
        Accepted(
            name: "a Hashable and Identifiable protocol with its own id, and a child that names Hashable again",
            source: """
                @GenerateSpies
                protocol Coinpurse: Identifiable, Hashable {
                    var id: UUID { get }
                    var owner: String { get }
                }

                @GenerateSpies
                protocol SharedCoinpurse: Coinpurse, Hashable {
                    func partner() -> String
                }
                """
        ),
        Accepted(
            name: "a protocol with a spied parent and Hashable",
            source: """
                @GenerateSpies
                protocol TaggedAccount: Account, Hashable {
                    func tag() -> String
                }
                """
        ),
        Accepted(
            name: "an actor protocol and a main-actor protocol that inherit Hashable",
            source: """
                @GenerateSpies
                protocol Cashier: Actor, Hashable {
                    func open()
                }

                @GenerateSpies
                @MainActor
                protocol Ribbon: Hashable {
                    func label() -> String
                }
                """
        ),
        Accepted(
            name: "an Equatable protocol that restates == with __shared operands and a Swift.Bool result",
            source: """
                @GenerateSpies
                protocol Banknote: Equatable {
                    static func == (left: __shared Self, right: __shared Self) -> Swift.Bool
                    func value() -> Int
                }
                """
        ),
        Accepted(
            name: "a protocol that names Equatable and Hashable together and restates hash(into:) -> Void",
            source: """
                @GenerateSpies
                protocol Giftcard: Equatable, Hashable {
                    func hash(into hasher: inout Hasher) -> Void
                    func code() -> String
                }
                """
        ),
    ]
}

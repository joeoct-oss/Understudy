//
//  AcceptedStaticForwardingDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of static requirement that a protocol's spy, or a double of one's own, passes on to
/// a working type, or can't. The `…StaticForwarding…Tests` suites build and run them.
extension ExpansionTests {
    static let staticForwardingAccepted: [Accepted] = [
        Accepted(
            name: "static requirements a working type gets: functions, properties and a stream",
            source: """
                @GenerateSpies
                protocol Toolbox {
                    static var limit: Int { get set }
                    static var unit: String { get }
                    static func length(of name: String) throws -> Int
                    static func open(_ drawer: String) throws(ToolboxError)
                    static func fetch(_ name: String) async throws -> String
                    static func first<Item: Equatable & Sendable>(of items: [Item]) -> Item?
                    static func make<Item: Sendable>(_ type: Item.Type) -> Item?
                    static func polish(_ name: inout String)
                    static func engrave(_ name: inout String) async throws
                    static func each(_ body: (String) throws -> Void) rethrows
                    static func check(_ isEmpty: @autoclosure () -> Bool) -> Bool
                    static func readings() -> AsyncStream<Int>
                }
                """
        ),
        Accepted(
            name: "static requirements a working type can't get",
            source: """
                enum Workshop {
                    @GenerateSpies
                    protocol Gauge: Identifiable {
                        static var level: Int { get async }
                        static var size: Int { get throws }
                        @available(macOS 13, *) static var recent: Int { get }
                        static func reading() -> Int
                        static func sum(_ numbers: Int...) -> Int
                        static func log(_ message: @autoclosure @Sendable () -> String) -> Int
                        static func matches(_ other: ID) -> Bool
                    }
                }
                """
        ),
        Accepted(
            name: "requirements that name the ID a parent has, beside ones a working type and a fake get",
            source: """
                @GenerateSpies
                protocol Numbered: Identifiable {
                    func number() -> Int
                }

                enum Workshop {
                    @GenerateSpies
                    protocol Ledger: Numbered {
                        static func pages() -> Int
                        static func accepts(_ other: ID) -> Bool
                        func lines() -> Int
                        func holds(_ other: ID) -> Bool
                    }
                }
                """
        ),
        Accepted(
            name: "requirements of a child protocol that name a type of the source's own called ID",
            source: """
                @GenerateSpies
                protocol Plain {
                    func weight() -> Int
                }

                enum Depot {
                    struct ID {}

                    @GenerateSpies
                    protocol Crate: Plain {
                        static func capacity() -> Int
                        static func accepts(_ label: ID) -> Bool
                        func contents() -> Int
                        func holds(_ label: ID) -> Bool
                    }
                }
                """
        ),
        Accepted(
            name: "functions of a child protocol with a generic parameter of their own named ID",
            source: """
                @GenerateSpies
                protocol Plain {
                    func weight() -> Int
                }

                @GenerateSpies
                protocol Fancy: Plain {
                    static func knows<ID: Sendable>(_ value: ID) -> Bool
                    func holds<ID: Sendable>(_ value: ID) -> Bool
                }
                """
        ),
        Accepted(
            name: "static requirements of a main actor protocol, with some on no actor and on another",
            source: """
                enum Workshop {
                    @MainActor
                    @GenerateSpies
                    protocol Canvas {
                        static var scale: Int { get }
                        static func size(of name: String) -> Int
                        nonisolated static func name() -> String
                        @Studio static func pixels() -> Int
                    }
                }
                """
        ),
        Accepted(
            name: "static requirements of an actor protocol",
            source: """
                @GenerateSpies
                protocol Vault: Actor {
                    static var kind: String { get }
                    static func capacity() -> Int
                    static func audit() async -> String
                    @MainActor static func label() -> String
                    func count() -> Int
                }
                """
        ),
        Accepted(
            name: "static requirements of an actor protocol that its spy would keep if they were the actor's own",
            source: """
                @GenerateSpies
                protocol Etcher: Actor {
                    static var depth: Int { get set }
                    static func polish(_ name: inout String)
                    static func each(_ body: (String) throws -> Void) rethrows
                    static func make<Item: Sendable>(_ type: Item.Type) -> Item?
                }
                """
        ),
        Accepted(
            name: "static requirements of a child protocol and its parent",
            source: """
                @GenerateSpies
                protocol Lantern {
                    static var brand: String { get }
                    static func fuel(for time: String) -> Int
                }

                @GenerateSpies
                protocol StormLantern: Lantern {
                    static var windLimit: Int { get }
                }
                """
        ),
        Accepted(
            name: "a static requirement beside an init",
            source: """
                @GenerateSpies
                protocol Engine {
                    init(name: String)
                    static func cylinders(of name: String) -> Int
                    func power() -> Int
                }
                """
        ),
        Accepted(
            name: "overloaded, deprecated, isolated and keyword-named static requirements of a Hashable protocol",
            source: """
                enum Workshop {
                    @GenerateSpies
                    protocol Palette: Hashable {
                        static func mix(_ color: String, with other: String) -> String
                        static func mix(_ color: String, over layers: Int) -> String
                        static func `default`() -> String
                        @MainActor static func shown() -> String
                        @available(*, deprecated, message: "Look at the label")
                        static func isPaint(_ name: String) -> Bool
                    }
                }
                """
        ),
        Accepted(
            name: "a static requirement and arguments with the names the spy of a working type uses",
            source: """
                @GenerateSpies
                protocol Curator {
                    static var __understudy_fakeType: Int { get }
                    static func read(_ Understudy: Int, statics: Int, type: Int) -> Int
                }
                """
        ),
        Accepted(
            name: "a class with static functions of every kind, a class func and a static property",
            source: """
                @GenerateSpies(forwardingTo: (any Mint).self)
                class SpyMint: Mint {
                    @SpiedProperty static var city: String
                    @Spied static func value(of coin: String) -> Int
                    @Spied class func motto() -> String
                    @Spied static func strike(_ coin: String) async throws -> String
                    @Spied static func polish(_ label: inout String)
                    @Spied static func first<Item: Sendable>(of items: [Item]) -> Item?
                    @Spied static func each(_ body: (String) throws -> Void) rethrows
                    @Spied static func check(_ isEmpty: @autoclosure () -> Bool) -> Bool
                    @Spied static func unlock(_ room: String) throws(MintError)
                    @Spied static func deliver(_ done: @escaping @Sendable (String) -> Void)
                    @Spied static func total(_ numbers: Int...) -> Int
                    @Spied static func log(_ message: @autoclosure @Sendable () -> String) -> Int
                }
                """
        ),
        Accepted(
            name: "static functions of a class that names associated types, or two protocols",
            source: """
                @GenerateSpies(forwardingTo: (any Shelf<String>).self)
                final class SpyShelf: Shelf {
                    @Spied static func width(of item: String) -> Int
                    @Spied func top() -> String
                }

                @GenerateSpies(forwardingTo: (any Opening & Closing).self)
                final class SpyKiosk: Opening, Closing {
                    @Spied static func opens() -> Int
                    @Spied static func closes() -> Int
                }
                """
        ),
        Accepted(
            name: "static functions of an actor and of a main actor class",
            source: """
                @GenerateSpies(forwardingTo: (any Bank).self)
                actor SpyBank: Bank {
                    @Spied static func branches() -> Int
                    @Spied static func audit() async -> String
                    @Spied @MainActor static func greeting() -> String
                    @Spied static func shorten(_ name: inout String)
                    @Spied static func eachBranch(_ body: (String) throws -> Void) rethrows
                    @Spied static func record<Item: Sendable>(_ type: Item.Type) -> Item?
                }

                @MainActor
                @GenerateSpies(forwardingTo: (any Lobby).self)
                final class SpyLobby: Lobby {
                    @Spied static func seats() -> Int
                    @Spied nonisolated static func floor() -> Int
                }
                """
        ),
    ]
}

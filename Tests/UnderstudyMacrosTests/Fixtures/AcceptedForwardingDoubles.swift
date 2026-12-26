//
//  AcceptedForwardingDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of requirement that a protocol's spy passes on to a working fake, or can't.
/// The `ProtocolSpyForwarding…Tests` suites, `ProtocolSpyKeptRequirementsTests`,
/// `ClassSpyForwardingTests` and the `ActorDouble…Tests` suites build and run them.
extension ExpansionTests {
    static let forwardingAccepted: [Accepted] = [
        Accepted(
            name: "requirements a working fake gets: functions, properties, subscripts and generics",
            source: """
                @GenerateSpies
                protocol Shelving {
                    var label: String { get set }
                    var count: Int { get }
                    subscript(position: Int) -> String { get set }
                    subscript(named name: String) -> Int { get async throws(ShelvingError) }
                    func lend(_ title: String) async throws(ShelvingError)
                    func echo<Value: Equatable>(_ value: Value) -> Value
                    func find<Value>(_ title: String, as type: Value.Type) -> Value?
                    func tidy(_ title: inout String)
                    func count(_ title: String, into copies: inout Int) async throws
                    func each(_ body: (String) throws -> Void) rethrows
                    func check(_ condition: @autoclosure () throws -> Bool) throws
                    func close(_ completion: @escaping () -> Void)
                }
                """
        ),
        Accepted(
            name: "requirements a working fake can't get",
            source: """
                @GenerateSpies
                protocol Counting {
                    var total: Int { get async throws }
                    var size: Int { get throws }
                    var shown: Int { get nonmutating set }
                    var cached: Int { mutating get }
                    @available(macOS 14, *) var recent: Int { get }
                    var level: Int { get async }
                    subscript(day day: Int) -> Int { get nonmutating set }
                    subscript(month month: Int) -> Int { mutating get }
                    static func reset()
                    func next() -> Int
                    func sum(_ numbers: Int...) -> Tally
                    func log(_ message: @autoclosure @Sendable () -> String) -> Tally
                }
                """
        ),
        Accepted(
            name: "a requirement and arguments with the names the spy of a working fake uses",
            source: """
                @GenerateSpies
                protocol Naming {
                    var __understudy_fake: Int { get }
                    subscript(__understudy_fake: Int) -> Int { get set }
                    func read(_ Understudy: Int) -> Int
                }
                """
        ),
        Accepted(
            name: "a parent with the name of the property that holds the working fake",
            source: """
                @GenerateSpies
                protocol __understudy_fake {
                    func downstairs() -> Int
                }

                @GenerateSpies
                protocol Upstairs: __understudy_fake {
                    func upstairs() -> Int
                }
                """
        ),
        Accepted(
            name: "a protocol with primary associated types that a working fake shares",
            source: """
                @GenerateSpies
                protocol Archive<Item> {
                    associatedtype Item
                    associatedtype Key where Key == Int

                    func keep(_ item: Item, under key: Key)
                    func item(under key: Key) -> Item?
                }
                """
        ),
        Accepted(
            name: "a child protocol and its parent, whose spies pass calls on to one working fake",
            source: """
                @GenerateSpies
                protocol Lamp {
                    var isOn: Bool { get set }

                    func describe(_ name: String) -> String
                }

                @GenerateSpies
                protocol Dimmer: Lamp {
                    func dim(to level: Int)
                    func level() -> Int
                }
                """
        ),
        Accepted(
            name: "a main actor protocol and an Identifiable one that a working fake stands behind",
            source: """
                enum Room {
                    @MainActor
                    @GenerateSpies
                    protocol BannerBoard {
                        var text: String { get set }

                        func show(for seconds: Int) async
                        nonisolated func name() -> String
                    }

                    @GenerateSpies
                    protocol Bookmark: Identifiable {
                        var id: String { get }

                        func title() -> String
                        func matches(_ other: ID) -> Bool
                    }
                }
                """
        ),
        Accepted(
            name: "requirements on another global actor than their protocol's, and an id on the main actor",
            source: """
                enum House {
                    @MainActor
                    @GenerateSpies
                    protocol Hall {
                        func guests() -> Int
                        @GardenActor func plants() async -> Int
                        @Shed func tools() async -> Int
                        nonisolated func address() -> String
                    }

                    @Shed
                    @GenerateSpies
                    protocol ToolRack {
                        func hammers() -> Int
                        nonisolated func label() -> String
                    }

                    @MainActor
                    @GenerateSpies
                    protocol Door: Identifiable {
                        nonisolated var id: String { get }

                        func knocks() -> Int
                    }
                }
                """
        ),
        Accepted(
            name: "requirements on global actors of a protocol on none, and attributes that aren't an actor",
            source: """
                enum House {
                    @GenerateSpies
                    protocol Yard: Sendable {
                        @MainActor
                        subscript(row row: Int) -> Int { get }

                        @MainActor func gates() -> Int
                        @GardenActor func beds() async -> Int
                        @Shed func barrows() async -> Int
                    }

                    @GenerateSpies
                    #if compiler(>=6.0)
                        @available(macOS 13, *)
                    #endif
                    protocol Window: Identifiable {
                        var id: String { get }
                    }
                }

                @usableFromInline
                @GenerateSpies
                protocol Glass: Identifiable {
                    var id: String { get }
                }
                """
        ),
        Accepted(
            name: "functions a working fake answers with a stream, or never returns from",
            source: """
                @GenerateSpies
                protocol Ticking {
                    func prices() -> AsyncStream<Int>
                    func rates() -> AsyncThrowingStream<Int, any Error>
                    func fail(_ reason: String) throws -> Never
                }
                """
        ),
        Accepted(
            name: "an actor protocol whose spy stands in front of a working actor",
            source: """
                @GenerateSpies
                public protocol Depot<Item>: Actor, Identifiable {
                    associatedtype Item: Sendable
                    nonisolated var id: Int { get }
                    var name: String { get set }
                    subscript(bay: Int) -> Item { get throws(DepotError) }
                    subscript(later: String) -> Item { get async throws }
                    func store(_ item: Item, in bay: Int) throws
                    func audit<Failure: Error>(_ failure: Failure.Type) throws(Failure)
                    func ship(_ label: inout String) async
                    nonisolated func title() -> String
                    func relabel(_ label: inout String)
                    func each(_ body: (Item) throws -> Void) rethrows
                }
                """
        ),
        Accepted(
            name: "a class whose spies stand in front of a working fake",
            source: """
                @MainActor
                @GenerateSpies(forwardingTo: (any Shelving).self)
                final class SpyShelving: Shelving {
                    @SpiedProperty var label: String
                    @SpiedProperty @available(macOS 14, *) var width: Int
                    @Spied static func reset()
                    subscript(position: Int) -> String { @Spied get {} @Spied set {} }
                    @Spied func lend(_ title: String) async throws(ShelvingError)
                    @Spied nonisolated func name() -> String
                    @Spied @Depot func crates() async -> Int
                    @Spied func echo<Value: Equatable>(_ value: Value) -> Value
                    @Spied func tidy(_ title: inout String)
                    @Spied func each(_ body: (String) throws -> Void) rethrows
                    @Spied func check(_ condition: @autoclosure () throws -> Bool) throws
                    @Spied func sum(_ numbers: Int...)
                }

                @GenerateSpies(forwardingTo: (any Ringing).self)
                final class SpyRinging: Ringing {
                    @Spied @MainActor func ring(times: Int) -> String
                }

                @objcMembers
                @GenerateSpies(forwardingTo: (any Ferry).self)
                final class SpyFerry: Ferry {
                    @Spied @Depot func unload() -> Bool
                    #if os(macOS)
                    @MainActor
                    #endif
                    @Spied func greet()
                    @Depot subscript(deck: String) -> Int { @Spied get {} }
                    @Spied nonisolated func name() -> String
                }

                @GenerateSpies(forwardingTo: (any Lighting).self)
                final class SpyLighting: Lighting {
                    @Spied @available(macOS 99, *) func dim(to level: Int) -> Bool
                    @available(macOS 99, *) subscript(room: String) -> Int { @Spied get {} @Spied set {} }
                    #if os(macOS)
                    @available(macOS 99, *)
                    #endif
                    @Spied func flash()
                    @Spied @available(macOS 99, *) func count(_ rooms: Int...)
                }

                @GenerateSpies(forwardingTo: (any Holding<Content>).self)
                final class SpyHolding<Content>: Holding {
                    @SpiedProperty var label: String
                    @Spied func open() -> Content
                }
                """
        ),
        Accepted(
            name: "an actor whose spies stand in front of a working fake",
            source: """
                @GenerateSpies(forwardingTo: (any Vault).self)
                public actor SpyVault: Vault {
                    @SpiedProperty public var label: String
                    subscript(place: Int) -> String { @Spied get throws(VaultError) {} }
                    @Spied public func withdraw(_ amount: Int) throws(VaultError) -> Int
                    @Spied public nonisolated func motto() -> String
                    @Spied public func audit(_ label: inout String) async throws -> Int
                    @Spied public func sum(_ numbers: Int...)
                }

                @GenerateSpies(forwardingTo: (any Chest<Content>).self)
                actor SpyChest<Content: Sendable>: Chest {
                    @Spied func open() throws -> Content
                    @Spied func peek() async -> Content
                }
                """
        ),
        Accepted(
            name: "an actor whose functions of every kind go to a working actor, or stay with the double",
            source: """
                @GenerateSpies(forwardingTo: (any Harbour).self)
                actor SpyHarbour: Harbour {
                    @Spied static func capacity() -> Int
                    @Spied func describe(_ text: @autoclosure () -> String) -> String
                    @Spied func arrivals() -> AsyncStream<Int>
                    @Spied func echo<Value: Sendable>(_ value: Value) -> Value
                    @Spied func relabel(_ label: inout String) async
                    @Spied func inspect(then body: @Sendable () throws -> Void) rethrows -> Int
                    @Spied func correct(_ name: inout String)
                    @Spied @MainActor func pilots() -> Int
                }

                @GenerateSpies(forwardingTo: (any Drawers).self)
                actor SpyDrawers: Drawers {
                    subscript(place: Int) -> String? { @Spied get {} @Spied set {} }
                    nonisolated subscript(name: String) -> Int { @Spied get {} }
                }
                """
        ),
        Accepted(
            name: "an actor that awaits a working fake of any kind, or names an executor the macro leaves alone",
            source: """
                @GenerateSpies(forwardingTo: (any Feed).self)
                actor SpyFeed: Feed {
                    @Spied func headline(at index: Int) async throws -> String
                }

                @GenerateSpies(forwardingTo: (any Signal).self)
                actor SpySignal: Signal {
                    nonisolated var unownedExecutor: UnownedSerialExecutor { MainActor.sharedUnownedExecutor }
                    @Spied func send(_ word: String) async -> String
                }

                @GenerateSpies(forwardingTo: (any Bell).self)
                actor SpyBell: Bell {
                    #if BELL_HAS_ITS_OWN_EXECUTOR
                    nonisolated var unownedExecutor: UnownedSerialExecutor { MainActor.sharedUnownedExecutor }
                    #endif
                    @Spied func ring() -> Int
                }
                """
        ),
    ]
}

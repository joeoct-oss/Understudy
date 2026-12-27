//
//  DoubleStaticForwardingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// What `forwardStatics(to:)` does on a class or an actor with `@Spied` static functions: calls the
/// test scripts no answer for go to the working type, in this test only.
@Suite("Static functions of a class or an actor stand in front of a working type")
struct DoubleStaticForwardingTests {
    @Test("A class passes on a static func and a class func, and a scripted answer comes first")
    func classStaticsReachTheType() async throws {
        try await SpyMint.withFreshSpies {
            SpyMint.forwardStatics(to: WorkingMint.self)
            SpyMint.valueSpy.willReturn(100, for: "medal")
            // `var` because the function changes it.
            var label = "coin"

            #expect(SpyMint.value(of: "coin") == 4)
            #expect(SpyMint.value(of: "medal") == 100)
            #expect(SpyMint.motto() == "Struck here")
            let struck = try await SpyMint.strike("penny")
            #expect(struck == "struck penny")
            await #expect(throws: MintError.closed) {
                try await SpyMint.strike("")
            }
            SpyMint.polish(&label)
            #expect(label == "polished coin")
            let coins = ["penny", "dime"]
            #expect(SpyMint.first(of: coins) == "penny")
            #expect(throws: MintError.closed) {
                try SpyMint.each { _ in throw MintError.closed }
            }
            #expect(SpyMint.check(label.isEmpty))

            let expected = ["coin", "medal"]
            #expect(SpyMint.valueSpy.calls == expected)
            #expect(SpyMint.mottoSpy.callCount == 1)
        }
    }

    @Test("Static functions with a typed throw or an escaping closure reach the type until they are scripted")
    func typedThrowsAndEscapingClosuresReachTheType() async throws {
        try await SpyMint.withFreshSpies {
            SpyMint.forwardStatics(to: WorkingMint.self)
            let delivered = Spy<String, Void>()

            #expect(throws: MintError.closed) {
                try SpyMint.unlock("")
            }
            try SpyMint.unlock("vault")
            SpyMint.deliver { coin in delivered(coin) }
            let expected = ["dime"]
            #expect(delivered.calls == expected)

            SpyMint.unlockSpy.willThrow(MintError.jammed)
            #expect(throws: MintError.jammed) {
                try SpyMint.unlock("vault")
            }
            SpyMint.deliverSpy.willReturn(())
            SpyMint.deliver { coin in delivered(coin) }
            #expect(delivered.callCount == 1)
            #expect(SpyMint.deliverSpy.callCount == 2)
        }
    }

    @Test("A subclass of the double passes a class func on too")
    func subclassReachesTheType() async throws {
        try await SpyMint.withFreshSpies {
            SpyMint.forwardStatics(to: WorkingMint.self)

            #expect(SpyBranchMint.motto() == "Struck here, at the branch")
        }
    }

    @Test("Static functions the type can't get, and a static property, stay with the double")
    func keptStaticsStayWithTheDouble() async throws {
        try await SpyMint.withFreshSpies {
            SpyMint.forwardStatics(to: WorkingMint.self)

            #expect(SpyMint.total(1, 2) == 0)
            #expect(SpyMint.log("full") == 0)
            #expect(SpyMint.city == "")
            SpyMint.city = "Cairo"
            #expect(SpyMint.city == "Cairo")
            #expect(WorkingMint.city == "Alexandria")

            SpyMint.citySpy.willReturn("Aswan")
            #expect(SpyMint.city == "Aswan")
        }
    }

    @Test("A class that names a protocol with associated types passes its static functions on")
    func staticsBesideAssociatedTypesReachTheType() async throws {
        try await SpyShelf.withFreshSpies {
            SpyShelf.forwardStatics(to: WorkingShelf.self)

            #expect(SpyShelf.width(of: "atlas") == 5)
            #expect(SpyShelf(forwardingTo: WorkingShelf()).top() == "atlas")
        }
    }

    @Test("A class that names two protocols passes on the static functions of both")
    func staticsOfTwoProtocolsReachTheType() async throws {
        try await SpyKiosk.withFreshSpies {
            SpyKiosk.forwardStatics(to: WorkingKiosk.self)

            #expect(SpyKiosk.opens() == 9)
            #expect(SpyKiosk.closes() == 17)
        }
    }

    @Test("An actor's static functions reach the type, one on the main actor too")
    func actorDoubleStaticsReachTheType() async throws {
        try await SpyBank.withFreshSpies {
            SpyBank.forwardStatics(to: WorkingBank.self)

            #expect(SpyBank.branches() == 12)
            #expect(await SpyBank.greeting() == "Welcome")
            #expect(await SpyBank.audit() == "audited")
            #expect(SpyBank.branchesSpy.callCount == 1)
        }
    }

    @Test("An actor's static functions with an inout, a rethrown closure or a metatype reach the type")
    func actorDoubleStaticsOfAnyShapeReachTheType() async throws {
        try await SpyBank.withFreshSpies {
            SpyBank.forwardStatics(to: WorkingBank.self)
            // `var` because the type changes it in place.
            var name = "Main Street"
            SpyBank.shorten(&name)
            // `var` because the closure adds each name it is handed.
            var seen: [String] = []
            SpyBank.eachBranch { found in seen.append(found) }
            let expected = ["harbour"]

            #expect(name == "Main")
            #expect(seen == expected)
            #expect(SpyBank.record(String.self) == "ledger")
            #expect(SpyBank.shortenSpy.callCount == 1)
        }
    }

    @Test("A main actor class passes on its static functions, but for one on no actor")
    func mainActorStaticsReachTheType() async throws {
        try await SpyLobby.withFreshSpies {
            SpyLobby.forwardStatics(to: WorkingLobby.self)

            #expect(await SpyLobby.seats() == 40)
            #expect(SpyLobby.floor() == 0)
        }
    }

    @Test("A class with only static functions takes a type")
    func doubleWithOnlyStaticsForwards() async throws {
        try await SpyKiosk.withFreshSpies {
            #expect(SpyKiosk.opens() == 0)
            SpyKiosk.forwardStatics(to: WorkingKiosk.self)
            _ = SpyKiosk()

            #expect(SpyKiosk.opens() == 9)
        }
    }

    @Test("The fake of an instance and the type of the statics are apart")
    func instanceAndStaticForwardingAreSeparate() async throws {
        try await SpyShelf.withFreshSpies {
            #expect(SpyShelf(forwardingTo: WorkingShelf()).top() == "atlas")
            #expect(SpyShelf.width(of: "atlas") == 0)

            SpyShelf.forwardStatics(to: WorkingShelf.self)

            #expect(SpyShelf.width(of: "atlas") == 5)
            #expect(SpyShelf().top() == "")
        }
    }

    @Test("Many tests at once, some with a type and some with none, never see each other's")
    func forwardingIsPerTest() async throws {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for index in 0..<100 {
                group.addTask {
                    let isForwarded = index.isMultiple(of: 2)
                    // `var` because the fresh spies' block sets it.
                    var isApart = false
                    try await SpyKiosk.withFreshSpies {
                        if isForwarded {
                            SpyKiosk.forwardStatics(to: WorkingKiosk.self)
                        }
                        await Task.yield()
                        isApart = SpyKiosk.opens() == (isForwarded ? 9 : 0) && SpyKiosk.opensSpy.callCount == 1
                    }
                    return isApart
                }
            }
            for try await isApart in group {
                #expect(isApart)
            }
        }
    }
}

private enum MintError: Error {
    case closed
    case jammed
}

// One static function for each kind the type gets or can't.
private protocol Mint {
    static var city: String { get set }

    static func value(of coin: String) -> Int
    static func motto() -> String
    static func strike(_ coin: String) async throws -> String
    static func polish(_ label: inout String)
    static func first<Item: Sendable>(of items: [Item]) -> Item?
    static func each(_ body: (String) throws -> Void) rethrows
    static func check(_ isEmpty: @autoclosure () -> Bool) -> Bool
    static func unlock(_ room: String) throws(MintError)
    static func deliver(_ done: @escaping @Sendable (String) -> Void)
    static func total(_ numbers: Int...) -> Int
    static func log(_ message: @autoclosure @Sendable () -> String) -> Int
}

@GenerateSpies(forwardingTo: (any Mint).self)

private class SpyMint: Mint {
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

private final class SpyBranchMint: SpyMint {
    override static func motto() -> String {
        super.motto() + ", at the branch"
    }
}

private enum WorkingMint: Mint {
    static var city: String {
        get { "Alexandria" }
        set { _ = newValue }
    }

    static func value(of coin: String) -> Int {
        coin.count
    }

    static func motto() -> String {
        "Struck here"
    }

    static func strike(_ coin: String) async throws -> String {
        guard !coin.isEmpty else {
            throw MintError.closed
        }
        return "struck " + coin
    }

    static func polish(_ label: inout String) {
        label = "polished " + label
    }

    static func first<Item: Sendable>(of items: [Item]) -> Item? {
        items.first
    }

    static func each(_ body: (String) throws -> Void) rethrows {
        try body("penny")
    }

    static func check(_ isEmpty: @autoclosure () -> Bool) -> Bool {
        !isEmpty()
    }

    static func unlock(_ room: String) throws(MintError) {
        guard !room.isEmpty else {
            throw .closed
        }
    }

    static func deliver(_ done: @escaping @Sendable (String) -> Void) {
        done("dime")
    }

    static func total(_: Int...) -> Int {
        100
    }

    static func log(_: @autoclosure @Sendable () -> String) -> Int {
        100
    }
}

private protocol Shelf<Item> {
    associatedtype Item

    static func width(of item: Item) -> Int

    func top() -> Item
}

@GenerateSpies(forwardingTo: (any Shelf<String>).self)

private final class SpyShelf: Shelf {
    @Spied static func width(of item: String) -> Int

    @Spied func top() -> String
}

private struct WorkingShelf: Shelf {
    static func width(of item: String) -> Int {
        item.count
    }

    func top() -> String {
        "atlas"
    }
}

private protocol Opening {
    static func opens() -> Int
}

private protocol Closing {
    static func closes() -> Int
}

@GenerateSpies(forwardingTo: (any Opening & Closing).self)

private final class SpyKiosk: Opening, Closing {
    @Spied static func opens() -> Int
    @Spied static func closes() -> Int
}

private enum WorkingKiosk: Opening, Closing {
    static func opens() -> Int {
        9
    }

    static func closes() -> Int {
        17
    }
}

private protocol Bank: Actor {
    static func branches() -> Int
    static func audit() async -> String
    @MainActor static func greeting() -> String

    static func shorten(_ name: inout String)
    static func eachBranch(_ body: (String) throws -> Void) rethrows
    static func record<Item: Sendable>(_ type: Item.Type) -> Item?
}

@GenerateSpies(forwardingTo: (any Bank).self)

private actor SpyBank: Bank {
    @Spied static func branches() -> Int
    @Spied static func audit() async -> String
    @Spied @MainActor static func greeting() -> String
    @Spied static func shorten(_ name: inout String)
    @Spied static func eachBranch(_ body: (String) throws -> Void) rethrows
    @Spied static func record<Item: Sendable>(_ type: Item.Type) -> Item?
}

private actor WorkingBank: Bank {
    static func branches() -> Int {
        12
    }

    static func audit() async -> String {
        await Task.yield()
        return "audited"
    }

    @MainActor
    static func greeting() -> String {
        "Welcome"
    }

    static func shorten(_ name: inout String) {
        name = String(name.prefix(4))
    }

    static func eachBranch(_ body: (String) throws -> Void) rethrows {
        try body("harbour")
    }

    static func record<Item: Sendable>(_: Item.Type) -> Item? {
        "ledger" as? Item
    }
}

@MainActor
private protocol Lobby {
    static func seats() -> Int
    nonisolated static func floor() -> Int
}

@MainActor
@GenerateSpies(forwardingTo: (any Lobby).self)

private final class SpyLobby: Lobby {
    @Spied static func seats() -> Int
    @Spied nonisolated static func floor() -> Int
}

@MainActor
private enum WorkingLobby: Lobby {
    static func seats() -> Int {
        40
    }

    nonisolated static func floor() -> Int {
        2
    }
}

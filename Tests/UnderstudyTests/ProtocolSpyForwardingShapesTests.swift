//
//  ProtocolSpyForwardingShapesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The protocols whose spies can stand in front of a working fake: with associated types, with
/// parents, on a global actor and `Identifiable`, and with functions that answer with a stream or
/// never return.
@Suite("Shapes of protocols whose spies stand in front of a working fake")
struct ProtocolSpyForwardingShapesTests {
    @Test("A protocol with primary associated types takes a fake of the same types")
    func associatedTypesForward() {
        let archive = ArchiveSpy<String>(forwardingTo: MemoryArchive<String>())
        archive.keep("Dune", under: 3)

        #expect(archive.item(under: 3) == "Dune")
        archive.itemSpy.willReturn("Scripted")
        #expect(archive.item(under: 3) == "Scripted")
        #expect(archive.keepSpy.lastCall?.key == 3)
    }

    @Test("A child's spy passes its own calls on, and its parent's through the parent's spy")
    func childAndParentForward() {
        let lamp = WorkingLamp()
        let double = DimmerSpy(forwardingTo: lamp, lamp: LampSpy(forwardingTo: lamp))

        double.isOn = true
        double.dim(to: 4)

        #expect(lamp.isOn)
        #expect(double.isOn)
        #expect(double.level() == 4)
        #expect(double.describe("lamp") == "lamp: 4")
        #expect(double.describeSpy.callCount == 1)
        #expect(double.isOnSpy.getCount == 1)
        double.describeSpy.willReturn("scripted")
        #expect(double.describe("lamp") == "scripted")
    }

    @MainActor
    @Test("A main actor protocol's spy calls the fake on the main actor, and keeps a nonisolated one")
    func globalActorProtocolForwards() async {
        let screen = WorkingBanner()
        let double = Room.BannerBoardSpy(forwardingTo: screen)

        double.text = "Saved"
        await double.show(for: 2)

        #expect(screen.text == "Saved")
        #expect(screen.seconds == 2)
        #expect(double.name() == "")
    }

    @Test("An Identifiable protocol's id and functions reach the fake, but for one that takes an ID")
    func identifiableProtocolForwards() {
        let double = Room.BookmarkSpy(forwardingTo: WorkingBookmark(id: "page-3"))

        #expect(double.id == "page-3")
        #expect(double.title() == "Page 3")
        #expect(!double.matches("page-3"))
        #expect(double.matchesSpy.callCount == 1)
    }

    @Test("A spy with nothing its fake can't get still has its usual initializer")
    func usualInitializerStays() {
        let double = LampSpy()

        double.isOn = true

        #expect(double.isOn)
        #expect(double.describe("lamp") == "")
    }

    @Test("A stream a call has no script for is the fake's, and adds no feed")
    func streamOfTheFakeReachesTheCaller() async {
        let double = TickingSpy(forwardingTo: WorkingTicker())

        // `var` because the loop adds each price it reads.
        var prices: [Int] = []
        for await price in double.prices() {
            prices.append(price)
        }

        let expected = [1, 2]
        #expect(prices == expected)
        #expect(double.pricesFeeds.all.isEmpty)
        #expect(double.pricesSpy.callCount == 1)
    }

    @Test("A throwing stream a call has no script for is the fake's, error included, and adds no feed")
    func throwingStreamOfTheFakeReachesTheCaller() async {
        let double = TickingSpy(forwardingTo: WorkingTicker())

        // `var` because the loop adds each rate it reads.
        var rates: [Int] = []
        await #expect(throws: TickerError(reason: "offline")) {
            for try await rate in double.rates() {
                rates.append(rate)
            }
        }

        let expected = [5]
        #expect(rates == expected)
        #expect(double.ratesFeeds.all.isEmpty)
        #expect(double.ratesSpy.callCount == 1)
    }

    @Test("A stream the test scripts wins over the fake's, throwing or not")
    func scriptedStreamsWinOverTheFake() async throws {
        let double = TickingSpy(forwardingTo: WorkingTicker())
        double.pricesSpy.willReturn(
            AsyncStream { continuation in
                continuation.yield(8)
                continuation.finish()
            }
        )
        double.ratesSpy.willReturn(
            AsyncThrowingStream { continuation in
                continuation.yield(9)
                continuation.finish()
            }
        )

        // `var` because each loop adds what it reads.
        var numbers: [Int] = []
        for await price in double.prices() {
            numbers.append(price)
        }
        for try await rate in double.rates() {
            numbers.append(rate)
        }

        let expected = [8, 9]
        #expect(numbers == expected)
    }

    @Test("A function that never returns ends as the fake ends it, or as the test scripts")
    func functionThatNeverReturnsForwards() {
        let double = TickingSpy(forwardingTo: WorkingTicker())

        #expect(throws: TickerError(reason: "closed")) { try double.fail("closed") }
        double.failSpy.willThrow(TickerError(reason: "scripted"))
        #expect(throws: TickerError(reason: "scripted")) { try double.fail("closed") }

        let reasons = ["closed", "closed"]
        #expect(double.failSpy.calls == reasons)
    }
}

@GenerateSpies
private protocol Ticking {
    func prices() -> AsyncStream<Int>
    func rates() -> AsyncThrowingStream<Int, any Error>
    func fail(_ reason: String) throws -> Never
}

private struct TickerError: Error, Equatable {
    let reason: String
}

// A ticker that gives two prices and ends, gives one rate and goes offline, and fails when told to.
private struct WorkingTicker: Ticking {
    func prices() -> AsyncStream<Int> {
        AsyncStream { continuation in
            continuation.yield(1)
            continuation.yield(2)
            continuation.finish()
        }
    }

    func rates() -> AsyncThrowingStream<Int, any Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(5)
            continuation.finish(throwing: TickerError(reason: "offline"))
        }
    }

    func fail(_ reason: String) throws -> Never {
        throw TickerError(reason: reason)
    }
}

// Keeps items under keys. `Key` is fixed, so only `Item` stays generic.
@GenerateSpies
private protocol Archive<Item> {
    associatedtype Item
    associatedtype Key where Key == Int

    func keep(_ item: Item, under key: Key)
    func item(under key: Key) -> Item?
}

// An archive that works, in memory.
private final class MemoryArchive<Item>: Archive {
    typealias Key = Int

    // `var` because `keep` adds to it.
    private var items: [Int: Item]

    init() {
        items = [:]
    }

    func keep(_ item: Item, under key: Int) {
        items[key] = item
    }

    func item(under key: Int) -> Item? {
        items[key]
    }
}

// A lamp a child protocol adds to.
@GenerateSpies
private protocol Lamp {
    var isOn: Bool { get set }

    func describe(_ name: String) -> String
}

// A lamp whose light can be dimmed.
@GenerateSpies
private protocol Dimmer: Lamp {
    func dim(to level: Int)
    func level() -> Int
}

// A lamp that works.
private final class WorkingLamp: Dimmer {
    // `var` because the protocol lets anyone set it.
    var isOn: Bool
    // `var` because `dim(to:)` sets it.
    private var current: Int

    init() {
        isOn = false
        current = 0
    }

    func describe(_ name: String) -> String {
        "\(name): \(current)"
    }

    func dim(to level: Int) {
        current = level
    }

    func level() -> Int {
        current
    }
}

// Protocols declared inside another type, where a requirement may leave the protocol's actor or
// name the `ID` of `Identifiable`: next to one at the top of a file, the macro also writes an
// extension that can't hold either.
private enum Room {
    // Shows a line of text on the main actor.
    @MainActor
    @GenerateSpies
    protocol BannerBoard {
        var text: String { get set }

        func show(for seconds: Int) async
        nonisolated func name() -> String
    }

    // Marks a page. `matches` takes the `ID` of `Identifiable`, which `any Bookmark` can't name.
    @GenerateSpies
    protocol Bookmark: Identifiable {
        var id: String { get }

        func title() -> String
        func matches(_ other: ID) -> Bool
    }
}

// A banner that works.
@MainActor
private final class WorkingBanner: Room.BannerBoard {
    // `var` because the protocol lets anyone set it.
    var text: String
    // `var` because `show(for:)` sets it.
    private(set) var seconds: Int

    init() {
        text = ""
        seconds = 0
    }

    func show(for seconds: Int) async {
        self.seconds = seconds
    }

    nonisolated func name() -> String {
        "banner"
    }
}

// A bookmark that works.
private struct WorkingBookmark: Room.Bookmark {
    let id: String

    func title() -> String {
        "Page 3"
    }

    func matches(_ other: String) -> Bool {
        other == id
    }
}

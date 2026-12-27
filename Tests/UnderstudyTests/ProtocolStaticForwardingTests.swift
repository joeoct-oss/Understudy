//
//  ProtocolStaticForwardingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// What `forwardStatics(to:)` does on a protocol's spy: static calls the test scripts no answer for
/// go to the working type, in this test only, and every call is recorded.
@Suite("A protocol's static spies stand in front of a working type")
struct ProtocolStaticForwardingTests {
    @Test("Static functions that throw, await or are generic reach the type, and are recorded")
    func staticCallsReachTheType() async throws {
        try await ToolboxSpy.withFreshSpies {
            ToolboxSpy.forwardStatics(to: WorkingToolbox.self)

            let length = try ToolboxSpy.length(of: "bolt")
            #expect(length == 4)
            #expect(throws: ToolboxError.empty) {
                try ToolboxSpy.length(of: "")
            }
            #expect(throws: ToolboxError.jammed) {
                try ToolboxSpy.open("drawer")
            }
            let fetched = try await ToolboxSpy.fetch("saw")
            #expect(fetched == "fetched saw")
            let sizes = [7, 8]
            #expect(ToolboxSpy.first(of: sizes) == 7)
            #expect(ToolboxSpy.make(Int.self) == nil)

            let expected = ["bolt", ""]
            #expect(ToolboxSpy.lengthSpy.calls == expected)
            #expect(ToolboxSpy.openSpy.callCount == 1)
            #expect(ToolboxSpy.fetchSpy.callCount == 1)
            #expect(ToolboxSpy.firstSpy.callCount == 1)
            #expect(ToolboxSpy.makeSpy.callCount == 1)
        }
    }

    @Test("Inout arguments, rethrown closures and autoclosures reach the type as the caller wrote them")
    func argumentsReachTheTypeAsWritten() async throws {
        try await ToolboxSpy.withFreshSpies {
            ToolboxSpy.forwardStatics(to: WorkingToolbox.self)
            // `var` because the functions change it.
            var label = "bolt"
            // `var` because the closure counts its calls.
            var visits = 0

            ToolboxSpy.polish(&label)
            #expect(label == "polished bolt")
            try await ToolboxSpy.engrave(&label)
            #expect(label == "engraved polished bolt")
            ToolboxSpy.each { _ in visits += 1 }
            #expect(visits == 2)
            #expect(throws: ToolboxError.jammed) {
                try ToolboxSpy.each { _ in throw ToolboxError.jammed }
            }
            #expect(ToolboxSpy.check(label.isEmpty))

            let expected = ["bolt"]
            #expect(ToolboxSpy.polishSpy.calls == expected)
            #expect(ToolboxSpy.eachSpy.callCount == 2)
            let checked = [false]
            #expect(ToolboxSpy.checkSpy.calls == checked)
        }
    }

    @Test("An answer scripted for an argument comes first, and other calls still reach the type")
    func scriptedStaticAnswerComesFirst() async throws {
        try await ToolboxSpy.withFreshSpies {
            ToolboxSpy.forwardStatics(to: WorkingToolbox.self)
            ToolboxSpy.lengthSpy.willReturn(100, for: "bolt")
            ToolboxSpy.fetchSpy.willGiveNext(.failure(ToolboxError.jammed))

            let scripted = try ToolboxSpy.length(of: "bolt")
            #expect(scripted == 100)
            #expect(try ToolboxSpy.length(of: "nut") == 3)
            await #expect(throws: ToolboxError.jammed) {
                try await ToolboxSpy.fetch("saw")
            }
            #expect(try await ToolboxSpy.fetch("saw") == "fetched saw")
        }
    }

    @Test("A static property's get reads the type's value, and a set writes it, until the test scripts one")
    func staticPropertyReachesTheType() async throws {
        try await ThermostatSpy.withFreshSpies {
            ThermostatSpy.forwardStatics(to: WorkingThermostat.self)

            ThermostatSpy.limit = 25

            #expect(ThermostatSpy.limit == 25)
            #expect(WorkingThermostat.limit == 25)
            #expect(ThermostatSpy.unit == "celsius")
            let expected = [25]
            #expect(ThermostatSpy.limitSpy.sets == expected)

            ThermostatSpy.limitSpy.willReturn(3)
            ThermostatSpy.limit = 4
            #expect(ThermostatSpy.limit == 4)
            #expect(WorkingThermostat.limit == 25)
        }
    }

    @Test("A settable static property doesn't stop a struct from being the spy's working fake")
    func structFakeStillFitsBesideASettableStatic() {
        let double = ThermostatSpy(forwardingTo: WorkingThermostat())

        #expect(double.reading() == 21)
    }

    @Test("A static stream is the test's feed before the type is there, and the type's after")
    func staticStreamReachesTheType() async throws {
        try await ThermostatSpy.withFreshSpies {
            let fed = ThermostatSpy.readings()
            let feed = try #require(ThermostatSpy.readingsFeeds.last)
            feed.yield(1)
            feed.finish()
            let fedReadings = await collected(fed)
            let expectedFed = [1]
            #expect(fedReadings == expectedFed)

            ThermostatSpy.forwardStatics(to: WorkingThermostat.self)
            let readings = await collected(ThermostatSpy.readings())
            let expected = [20, 21]
            #expect(readings == expected)
            #expect(ThermostatSpy.readingsFeeds.all.count == 1)
            #expect(ThermostatSpy.readingsSpy.callCount == 2)
        }
    }

    @Test("Many tests at once, some with a type and some with none, never see each other's")
    func forwardingIsPerTest() async throws {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for index in 0..<200 {
                group.addTask {
                    // `var` because the fresh spies' block sets it.
                    var isApart = false
                    try await ToolboxSpy.withFreshSpies {
                        if index.isMultiple(of: 2) {
                            ToolboxSpy.forwardStatics(to: WorkingToolbox.self)
                        }
                        await Task.yield()
                        let length = try ToolboxSpy.length(of: "bolt")
                        isApart = length == (index.isMultiple(of: 2) ? 4 : 0) && ToolboxSpy.lengthSpy.callCount == 1
                    }
                    return isApart
                }
            }
            for try await isApart in group {
                #expect(isApart)
            }
        }
    }

    @Test("A second type takes the place of the first, and drops what was scripted before it")
    func forwardingAgainChangesTheType() async throws {
        try await ToolboxSpy.withFreshSpies {
            ToolboxSpy.forwardStatics(to: WorkingToolbox.self)
            ToolboxSpy.lengthSpy.willReturn(100)

            ToolboxSpy.forwardStatics(to: SpareToolbox.self)

            let length = try ToolboxSpy.length(of: "bolt")
            #expect(length == -1)
        }
    }

    @Test("A reset forgets the calls and keeps the type, and willForward goes back to it")
    func resetKeepsForwardingStatics() async throws {
        try await ToolboxSpy.withFreshSpies {
            ToolboxSpy.forwardStatics(to: WorkingToolbox.self)
            _ = try ToolboxSpy.length(of: "bolt")

            ToolboxSpy.lengthSpy.reset()
            #expect(try ToolboxSpy.length(of: "nut") == 3)
            #expect(ToolboxSpy.lengthSpy.callCount == 1)

            ToolboxSpy.lengthSpy.willReturn(9)
            #expect(try ToolboxSpy.length(of: "nut") == 9)
            ToolboxSpy.lengthSpy.willForward()
            #expect(try ToolboxSpy.length(of: "nut") == 3)
        }
    }

    // Everything `stream` gives.
    private func collected(_ stream: AsyncStream<Int>) async -> [Int] {
        // `var` because the loop adds each value it reads.
        var values: [Int] = []
        for await value in stream {
            values.append(value)
        }
        return values
    }
}

private enum ToolboxError: Error {
    case empty
    case jammed
}

// A static function of each kind a type can get.
@GenerateSpies
private protocol Toolbox {
    static func length(of name: String) throws -> Int
    static func open(_ drawer: String) throws(ToolboxError)
    static func fetch(_ name: String) async throws -> String
    static func first<Item: Equatable & Sendable>(of items: [Item]) -> Item?
    static func make<Item: Sendable>(_ type: Item.Type) -> Item?
    static func polish(_ name: inout String)
    static func engrave(_ name: inout String) async throws
    static func each(_ body: (String) throws -> Void) rethrows
    static func check(_ isEmpty: @autoclosure () -> Bool) -> Bool
}

// A toolbox that works, and keeps no state.
private enum WorkingToolbox: Toolbox {
    static func length(of name: String) throws -> Int {
        guard !name.isEmpty else {
            throw ToolboxError.empty
        }
        return name.count
    }

    static func open(_: String) throws(ToolboxError) {
        throw .jammed
    }

    static func fetch(_ name: String) async throws -> String {
        await Task.yield()
        return "fetched " + name
    }

    static func first<Item: Equatable & Sendable>(of items: [Item]) -> Item? {
        items.first
    }

    static func make<Item: Sendable>(_: Item.Type) -> Item? {
        nil
    }

    static func polish(_ name: inout String) {
        name = "polished " + name
    }

    static func engrave(_ name: inout String) async throws {
        await Task.yield()
        name = "engraved " + name
    }

    static func each(_ body: (String) throws -> Void) rethrows {
        try body("saw")
        try body("bolt")
    }

    static func check(_ isEmpty: @autoclosure () -> Bool) -> Bool {
        !isEmpty()
    }
}

// Another toolbox, whose answers a test tells from the first one's.
private enum SpareToolbox: Toolbox {
    static func length(of _: String) throws -> Int {
        -1
    }

    static func open(_: String) throws(ToolboxError) { }

    static func fetch(_ name: String) async throws -> String {
        name
    }

    static func first<Item: Equatable & Sendable>(of items: [Item]) -> Item? {
        items.first
    }

    static func make<Item: Sendable>(_: Item.Type) -> Item? {
        nil
    }

    static func polish(_: inout String) { }

    static func engrave(_: inout String) async throws { }

    static func each(_: (String) throws -> Void) rethrows { }

    static func check(_: @autoclosure () -> Bool) -> Bool {
        false
    }
}

// Static properties and a stream, next to a function an instance answers.
@GenerateSpies
private protocol Thermostat {
    static var limit: Int { get set }
    static var unit: String { get }

    static func readings() -> AsyncStream<Int>

    func reading() -> Int
}

// A thermostat that works. One test sets its limit.
private struct WorkingThermostat: Thermostat {
    // Keeps the limit under a lock.
    private static let keptLimit = PropertySpy<Int>(returning: 20)

    static var limit: Int {
        get { keptLimit.value }
        set { keptLimit.set(newValue) }
    }

    static var unit: String {
        "celsius"
    }

    static func readings() -> AsyncStream<Int> {
        AsyncStream { continuation in
            continuation.yield(20)
            continuation.yield(21)
            continuation.finish()
        }
    }

    func reading() -> Int {
        21
    }
}

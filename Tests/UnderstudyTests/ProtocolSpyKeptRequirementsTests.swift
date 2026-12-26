//
//  ProtocolSpyKeptRequirementsTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The requirements a protocol's spy can't pass on to its working fake, each of which answers as it
/// does with no fake, and the names a protocol may share with what the macro writes.
@Suite("Requirements a working fake never gets")
struct ProtocolSpyKeptRequirementsTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let double: MeteringSpy

    init() {
        double = MeteringSpy(
            forwardingTo: WorkingMeter(),
            size: 3,
            shown: 4,
            cached: 5,
            recent: 6,
            level: 11,
            log: MeterEntry(line: 7)
        )
    }

    @Test("A property whose get throws answers what the initializer took, or what the test scripts")
    func throwingPropertyIsKept() {
        #expect(double.size == 3)
        double.sizeSpy.willReturn(8)
        #expect(double.size == 8)
        #expect(double.reading() == 100)
    }

    @Test("A property with a mutating or nonmutating accessor keeps its own value")
    func propertyWithAModifierIsKept() {
        double.shown = 9

        #expect(double.shown == 9)
        #expect(double.cached == 5)
    }

    @Test(
        "A subscript with a mutating or nonmutating accessor never reaches the fake, and answers what the test scripts"
    )
    func subscriptWithAModifierIsKept() {
        #expect(double[day: 1] == 0)
        #expect(double[month: 2] == 0)

        double.subscriptDaySpy.willReturn(12)
        double.subscriptMonthSpy.willReturn(13)

        #expect(double[day: 1] == 12)
        #expect(double[month: 2] == 13)
        #expect(double.subscriptDaySpy.callCount == 2)
    }

    @Test("A property whose get is async answers what the initializer took, or what the test scripts")
    func asyncPropertyIsKept() {
        #expect(double.level == 11)
        double.levelSpy.willReturn(14)
        #expect(double.level == 14)
    }

    @Test("A property with an attribute answers what the initializer took")
    func propertyWithAnAttributeIsKept() {
        #expect(double.recent == 6)
    }

    @Test("A function with a Sendable autoclosure answers what the initializer took, and is recorded")
    func sendableAutoclosureIsKept() {
        #expect(double.log("Read twice") == MeterEntry(line: 7))
        #expect(double.logSpy.callCount == 1)
    }

    @Test("A static function answers as usual, next to one that reaches the fake")
    func staticFunctionIsKept() async throws {
        try await MeteringSpy.withFreshSpies {
            MeteringSpy.unitSpy.willReturn("litre")
            #expect(MeteringSpy.unit() == "litre")
        }
    }

    @Test("A requirement and arguments that share a name with the macro's own reach the fake")
    func sharedNamesForward() {
        let fake = WorkingNames()
        let names = NamingSpy(forwardingTo: fake)

        names[2] = 20

        #expect(names[2] == 20)
        #expect(fake.numbers[2] == 20)
        #expect(names.__understudy_fake == 1)
        #expect(names.read(5) == 6)
    }

    @Test("A child of a protocol named as the macro's own property keeps its fake apart from its parent's")
    func parentWithTheMacrosNameIsKeptApart() {
        let double = UpstairsSpy(
            forwardingTo: WorkingFloors(answer: 1),
            __understudy_fake: __understudy_fakeSpy(forwardingTo: WorkingFloors(answer: 2))
        )

        #expect(double.upstairs() == 1)
        #expect(double.downstairs() == 2)
        double.upstairsSpy.willReturn(3)
        #expect(double.upstairs() == 3)
        #expect(double.downstairs() == 2)
    }
}

// What a water meter does: `reading`, which a spy passes on, and one of each shape it can't.
@GenerateSpies
private protocol Metering {
    var size: Int { get throws }
    var shown: Int { get nonmutating set }

    var cached: Int {
        mutating get
    }
    @available(macOS 13, *) var recent: Int { get }
    var level: Int { get async }

    static func unit() -> String

    func reading() -> Int
    func log(_ message: @autoclosure @Sendable () -> String) -> MeterEntry

    subscript(day day: Int) -> Int { get nonmutating set }

    subscript(month month: Int) -> Int {
        mutating get
    }
}

private struct MeterEntry: Equatable {
    let line: Int
}

// A meter that works, whose answers a test tells from the ones the spy keeps.
private final class WorkingMeter: Metering {
    let size: Int
    let recent: Int
    let cached: Int
    let level: Int
    // `var` because the protocol lets anyone set it.
    var shown: Int

    init() {
        size = 100
        recent = 100
        cached = 100
        level = 100
        shown = 100
    }

    static func unit() -> String {
        "cubic metre"
    }

    func reading() -> Int {
        100
    }

    func log(_: @autoclosure @Sendable () -> String) -> MeterEntry {
        MeterEntry(line: 100)
    }

    subscript(day day: Int) -> Int {
        get { day }
        set { shown = newValue }
    }

    subscript(month month: Int) -> Int {
        month
    }
}

// The names the macro uses for its own property and for the module it calls.
@GenerateSpies
private protocol Naming {
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own name is what this tests
    var __understudy_fake: Int { get }

    // swiftlint:disable:next identifier_name - the macro's own name is what this tests
    subscript(__understudy_fake: Int) -> Int { get set }

    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own name is what this tests
    func read(_ Understudy: Int) -> Int
}

private final class WorkingNames: Naming {
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own name is what this tests
    let __understudy_fake: Int
    // `var` because the subscript sets it.
    private(set) var numbers: [Int: Int]

    init() {
        __understudy_fake = 1
        numbers = [:]
    }

    subscript(position: Int) -> Int {
        get { numbers[position, default: 0] }
        set { numbers[position] = newValue }
    }

    func read(_ number: Int) -> Int {
        number + 1
    }
}

// A protocol with the name of the macro's own property, which a child's spy also gives to the spy
// of this parent.
// swift-format-ignore: TypeNamesShouldBeCapitalized
@GenerateSpies
// swiftlint:disable:next type_name - the macro's own name is what this tests
private protocol __understudy_fake {
    func downstairs() -> Int
}

@GenerateSpies
private protocol Upstairs: __understudy_fake {
    func upstairs() -> Int
}

// Floors that work, whose answer tells one fake from the other.
private struct WorkingFloors: Upstairs {
    let answer: Int

    func downstairs() -> Int {
        answer
    }

    func upstairs() -> Int {
        answer
    }
}

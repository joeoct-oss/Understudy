//
//  ClassSpyForwardingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// A class marked `@GenerateSpies(forwardingTo:)`: a call with no script goes to the working fake,
/// and every call is recorded.
@Suite("Class spies in front of a working fake")
struct ClassSpyForwardingTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let larder: WorkingLarder
    private let double: SpyLarder

    init() {
        larder = WorkingLarder()
        double = SpyLarder(
            forwardingTo: larder,
            total: LarderTotal(count: 7),
            log: LarderTotal(count: 8)
        )
    }

    @Test("A call with no script reaches the fake, and a scripted one doesn't")
    func functionsForward() async throws {
        try await double.store("salt")
        double.storeSpy.willThrow(LarderError.full)
        await #expect(throws: LarderError.full) {
            try await double.store("rice")
        }

        let expected = ["salt"]
        #expect(larder.items == expected)
        #expect(double.item(at: 0) == "salt")
        #expect(double.item(at: 4) == nil)
        #expect(double.storeSpy.callCount == 2)
    }

    @Test("Generic, inout, rethrows and autoclosure arguments reach the fake as the caller gave them")
    func argumentsForward() async throws {
        try await double.store("salt")
        // `var` because the double takes it `inout`.
        var label = "salt"
        // `var` because the closure adds to it.
        var seen: [String] = []
        double.tidy(&label)
        double.each { item in
            seen.append(item)
        }
        #expect(throws: LarderError.full) {
            try double.each { _ in
                throw LarderError.full
            }
        }

        let expected = ["salt"]
        #expect(label == "SALT")
        #expect(seen == expected)
        #expect(double.echo(3) == 3)
        #expect(try double.check(label.isEmpty) == false)
        #expect(double.eachSpy.callCount == 2)
        let checks = [false]
        #expect(double.checkSpy.calls == checks)
    }

    @Test("A property's set reaches the fake when the protocol lets it be set, and stays on the double otherwise")
    func propertiesForward() {
        double.name = "Cellar"
        #expect(larder.name == "Cellar")
        #expect(double.name == "Cellar")
        #expect(double.shelves == 3)

        double.shelves = 5
        #expect(double.shelves == 5)
        #expect(larder.shelves == 3)
        double.nameSpy.willReturn("Scripted")
        #expect(double.name == "Scripted")

        double.name = "Pantry"
        #expect(double.name == "Pantry")
        #expect(larder.name == "Cellar")
    }

    @Test("A requirement the fake can't get answers what the initializer took, and a static one its obvious answer")
    func keptRequirements() {
        #expect(double.total(1, 2) == LarderTotal(count: 7))
        #expect(double.log("Opened") == LarderTotal(count: 8))
        #expect(SpyLarder.capacity() == 0)
    }

    @Test("The class keeps its usual initializer, with no fake")
    func usualInitializer() {
        let plain = SpyLarder(
            name: "Plain",
            shelves: 1,
            echo: 0,
            total: LarderTotal(count: 0),
            log: LarderTotal(count: 0)
        )

        #expect(plain.name == "Plain")
        #expect(plain.item(at: 0) == nil)
    }

    @MainActor
    @Test("A main actor class calls the fake on the main actor, properties included")
    func mainActorClassForwards() async {
        let sign = WorkingSign()
        let spySign = SpySign(forwardingTo: sign)

        spySign.text = "Open"
        await spySign.blink(times: 2)

        #expect(sign.text == "Open")
        #expect(sign.blinks == 2)
        #expect(spySign.text == "Open")
    }

    @MainActor
    @Test("A main actor function of a class with no actor reaches the fake on the main actor")
    func mainActorFunctionForwards() {
        let bell = SpyBell(forwardingTo: WorkingBell())

        #expect(bell.ring(times: 2) == "ding ding")
        bell.ringSpy.willReturn("scripted")
        #expect(bell.ring(times: 1) == "scripted")
        let expected = [2, 1]
        #expect(bell.ringSpy.calls == expected)
    }

    @MainActor
    @Test("A main actor class keeps a property with an attribute and functions that leave the main actor")
    func requirementsOffTheActorAreKept() async {
        let double = SpyStall(forwardingTo: WorkingStall(), recent: 5)

        #expect(double.apples() == 100)
        #expect(double.recent == 5)
        #expect(await double.crates() == 0)
        #expect(double.address() == "")
        #expect(double.cratesSpy.callCount == 1)
    }

    @Test("A class generic over its protocol's associated type passes functions on, and keeps its properties")
    func genericClassForwards() {
        let drawer = SpyDrawer<String>(forwardingTo: WorkingDrawer(content: "forks"), label: "Script")

        #expect(drawer.open() == "forks")
        #expect(drawer.label == "Script")
    }

    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test("A function that needs a newer system reaches the fake there, its @available in an #if or not")
    func functionsWithAvailabilityForward() {
        let double = SpyLantern(forwardingTo: WorkingLantern())

        #expect(double.dim(to: 3) == "dimmed to 3")
        #expect(double.flash() == "flashed")
        double.dimSpy.willReturn("scripted")
        #expect(double.dim(to: 4) == "scripted")
        let expected = [3, 4]
        #expect(double.dimSpy.calls == expected)
    }

    // `@Spied` on a `get` or a `set` needs Swift 6.4.
    #if compiler(>=6.4)
        @Test("A subscript's get and set reach the fake, until the test scripts them")
        func subscriptForwards() {
            let rack = WorkingRack()
            let double = SpyRack(forwardingTo: rack)

            double[2] = "port"
            #expect(rack[2] == "port")
            #expect(double[2] == "port")
            double.subscriptSpy.willReturn("scripted")
            #expect(double[2] == "scripted")
            #expect(double.subscriptSetSpy.lastCall?.newValue == "port")
        }

        @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
        @Test("A subscript that needs a newer system reaches the fake there")
        func subscriptWithAvailabilityForwards() {
            let locker = WorkingLocker()
            let double = SpyLocker(forwardingTo: locker)

            double[1] = "coat"
            #expect(locker[1] == "coat")
            #expect(double[1] == "coat")
            #expect(double.subscriptSpy.callCount == 1)
        }
    #endif
}

private enum LarderError: Error {
    case full
}

private struct LarderTotal: Equatable {
    let count: Int
}

// What a larder does.
private protocol Larder {
    var name: String { get set }
    var shelves: Int { get }

    static func capacity() -> Int

    func store(_ item: String) async throws(LarderError)
    func item(at place: Int) -> String?
    func echo<Value: Equatable>(_ value: Value) -> Value
    func tidy(_ label: inout String)
    func each(_ body: (String) throws -> Void) rethrows
    func check(_ condition: @autoclosure () throws -> Bool) throws -> Bool
    func total(_ numbers: Int...) -> LarderTotal
    func log(_ message: @autoclosure @Sendable () -> String) -> LarderTotal
}

// The larder's double, in front of a working one.
@GenerateSpies(
    forwardingTo: (any Larder).self
)
private final class SpyLarder: Larder {
    @SpiedProperty var name: String
    @SpiedProperty var shelves: Int

    @Spied static func capacity() -> Int

    @Spied func store(_ item: String) async throws(LarderError)
    @Spied func item(at place: Int) -> String?
    @Spied func echo<Value: Equatable>(_ value: Value) -> Value
    @Spied func tidy(_ label: inout String)
    @Spied func each(_ body: (String) throws -> Void) rethrows
    @Spied func check(_ condition: @autoclosure () throws -> Bool) throws -> Bool
    @Spied func total(_ numbers: Int...) -> LarderTotal
    @Spied func log(_ message: @autoclosure @Sendable () -> String) -> LarderTotal
}

// A larder that works, in memory.
private final class WorkingLarder: Larder {
    // `var` because the protocol lets anyone set it.
    var name: String
    // `var` because `store` adds to it.
    private(set) var items: [String]
    let shelves: Int

    init() {
        name = "Larder"
        items = []
        shelves = 3
    }

    static func capacity() -> Int {
        9
    }

    func store(_ item: String) async throws(LarderError) {
        items.append(item)
    }

    func item(at place: Int) -> String? {
        items.indices.contains(place) ? items[place] : nil
    }

    func echo<Value: Equatable>(_ value: Value) -> Value {
        value
    }

    func tidy(_ label: inout String) {
        label = label.uppercased()
    }

    func each(_ body: (String) throws -> Void) rethrows {
        try items.forEach(body)
    }

    func check(_ condition: @autoclosure () throws -> Bool) throws -> Bool {
        try condition()
    }

    func total(_ numbers: Int...) -> LarderTotal {
        LarderTotal(count: numbers.count)
    }

    func log(_: @autoclosure @Sendable () -> String) -> LarderTotal {
        LarderTotal(count: 1)
    }
}

// A sign on the main actor.
@MainActor
private protocol Sign {
    var text: String { get set }

    func blink(times: Int) async
}

@MainActor
@GenerateSpies(
    forwardingTo: (any Sign).self
)
private final class SpySign: Sign {
    @SpiedProperty var text: String

    @Spied func blink(times: Int) async
}

// A sign that works.
@MainActor
private final class WorkingSign: Sign {
    // `var` because the protocol lets anyone set it.
    var text: String
    // `var` because `blink(times:)` adds to it.
    private(set) var blinks: Int

    init() {
        text = ""
        blinks = 0
    }

    func blink(times: Int) async {
        blinks += times
    }
}

// A bell rung on the main actor.
private protocol Bell {
    @MainActor func ring(times: Int) -> String
}

@GenerateSpies(
    forwardingTo: (any Bell).self
)
private final class SpyBell: Bell {
    @Spied @MainActor func ring(times: Int) -> String
}

// A bell that works.
private struct WorkingBell: Bell {
    func ring(times: Int) -> String {
        Array(repeating: "ding", count: times).joined(separator: " ")
    }
}

// An actor whose name doesn't say so.
@globalActor
private actor Depot {
    static let shared = Depot()
}

// A market stall on the main actor, whose crates are in the depot.
@MainActor
private protocol Stall {
    @available(macOS 13, *) var recent: Int { get }

    func apples() -> Int
    @Depot func crates() async -> Int
    nonisolated func address() -> String
}

@MainActor
@GenerateSpies(
    forwardingTo: (any Stall).self
)
private final class SpyStall: Stall {
    @SpiedProperty @available(macOS 13, *) var recent: Int

    @Spied func apples() -> Int
    @Spied @Depot func crates() async -> Int
    @Spied nonisolated func address() -> String
}

// A stall that works, whose answers a test tells from the ones the double keeps.
@MainActor
private final class WorkingStall: Stall {
    var recent: Int {
        100
    }

    func apples() -> Int {
        100
    }

    @Depot
    func crates() async -> Int {
        100
    }

    nonisolated func address() -> String {
        "Market Square"
    }
}

// A drawer of one kind of thing.
private protocol Drawer<Content> {
    associatedtype Content

    var label: String { get }

    func open() -> Content?
}

@GenerateSpies(
    forwardingTo: (any Drawer<Content>).self
)
private final class SpyDrawer<Content>: Drawer {
    @SpiedProperty var label: String

    @Spied func open() -> Content?
}

// A drawer that works.
private struct WorkingDrawer<Content>: Drawer {
    let content: Content

    var label: String {
        "Drawer"
    }

    func open() -> Content? {
        content
    }
}

// A lantern whose functions came with a later system.
private protocol Lantern {
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func dim(to level: Int) -> String

    #if !os(Linux)
        @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    #endif
    func flash() -> String
}

@GenerateSpies(
    forwardingTo: (any Lantern).self
)
private final class SpyLantern: Lantern {
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Spied func dim(to level: Int) -> String

    #if !os(Linux)
        @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    #endif
    @Spied func flash() -> String
}

// A lantern that works.
private struct WorkingLantern: Lantern {
    func dim(to level: Int) -> String {
        "dimmed to \(level)"
    }

    func flash() -> String {
        "flashed"
    }
}

#if compiler(>=6.4)
    // Holds coats by number, on a later system.
    private protocol Locker {
        @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
        subscript(number: Int) -> String? { get set }
    }

    @GenerateSpies(
        forwardingTo: (any Locker).self
    )
    private final class SpyLocker: Locker {
        @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
        subscript(number: Int) -> String? {
            @Spied get { }
            // The macro writes the set, so its empty body has no use for the new value yet.
            // swiftlint:disable:next unused_setter_value
            @Spied set { }
        }
    }

    // A locker that works.
    private final class WorkingLocker: Locker {
        // `var` because the subscript's `set` fills it.
        private var coats: [Int: String]

        init() {
            coats = [:]
        }

        subscript(number: Int) -> String? {
            get { coats[number] }
            set { coats[number] = newValue }
        }
    }

    // Holds bottles by place.
    private protocol Rack {
        subscript(place: Int) -> String? { get set }
    }

    @GenerateSpies(
        forwardingTo: (any Rack).self
    )
    private final class SpyRack: Rack {
        subscript(place: Int) -> String? {
            @Spied get { }
            // The macro writes the set, so its empty body has no use for the new value yet.
            // swiftlint:disable:next unused_setter_value
            @Spied set { }
        }
    }

    // A rack that works.
    private final class WorkingRack: Rack {
        // `var` because the subscript's `set` fills it.
        private var bottles: [Int: String]

        init() {
            bottles = [:]
        }

        subscript(place: Int) -> String? {
            get { bottles[place] }
            set { bottles[place] = newValue }
        }
    }
#endif

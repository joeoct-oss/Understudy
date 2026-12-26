//
//  ClassSpyForwardingIsolationTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Observation
import Testing
import Understudy

/// A class marked `@GenerateSpies(forwardingTo:)` whose requirements are on a global actor or need
/// a newer system: each reaches the working fake where the fake has it.
@Suite("Class spies in front of a working fake, on actors and newer systems")
struct ClassSpyForwardingIsolationTests {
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

    @Test(
        "A function on a global actor reaches the fake there, whatever the actor's name, its attribute in an #if or not"
    )
    func functionsOnActorsForward() async {
        let double = SpyFerry(forwardingTo: WorkingFerry())

        #expect(await double.unload() == "unloaded")
        #expect(await double.greet() == "Welcome aboard")
        #expect(double.unloadSpy.callCount == 1)
    }

    @available(macOS 14, iOS 17, tvOS 17, watchOS 10, visionOS 1, *)
    @Test("An observable class passes on functions that name their isolation")
    func observableClassForwards() async {
        let double = SpyBuoy(forwardingTo: WorkingBuoy())

        #expect(double.depth() == 12)
        #expect(await double.ring() == "clang")
        #expect(double.depthSpy.callCount == 1)
    }

    // `@Spied` on a `get` or a `set` needs Swift 6.4.
    #if compiler(>=6.4)
        @Test("A subscript on a global actor reaches the fake there, whatever the actor's name")
        func subscriptOnAnActorForwards() async {
            let double = SpyPallets(forwardingTo: WorkingPallets())

            #expect(await double[2] == "pallet 2")
            #expect(double.subscriptSpy.callCount == 1)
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

// A ferry unloaded at the depot, whose crew is on the main actor.
private protocol Ferry: Sendable {
    @Depot func unload() -> String
    @MainActor func greet() -> String
}

@GenerateSpies(
    forwardingTo: (any Ferry).self
)
private final class SpyFerry: Ferry {
    @Spied @Depot func unload() -> String

    #if compiler(>=6)
        @MainActor
    #endif
    @Spied func greet() -> String
}

// A ferry that works.
private struct WorkingFerry: Ferry {
    func unload() -> String {
        "unloaded"
    }

    func greet() -> String {
        "Welcome aboard"
    }
}

// A buoy that rings on the main actor.
private protocol Buoy {
    func depth() -> Int
    @MainActor func ring() -> String
}

@available(macOS 14, iOS 17, tvOS 17, watchOS 10, visionOS 1, *)
@Observable
@GenerateSpies(
    forwardingTo: (any Buoy).self
)
private final class SpyBuoy: Buoy {
    @Spied nonisolated func depth() -> Int
    @Spied @MainActor func ring() -> String
}

// A buoy that works.
private struct WorkingBuoy: Buoy {
    func depth() -> Int {
        12
    }

    func ring() -> String {
        "clang"
    }
}

#if compiler(>=6.4)
    // Holds pallets by number, at the depot.
    private protocol Pallets: Sendable {
        @Depot subscript(number: Int) -> String { get }
    }

    @GenerateSpies(
        forwardingTo: (any Pallets).self
    )
    private final class SpyPallets: Pallets {
        @Depot subscript(number: Int) -> String {
            @Spied get { }
        }
    }

    // Pallets that are there.
    private struct WorkingPallets: Pallets {
        subscript(number: Int) -> String {
            "pallet \(number)"
        }
    }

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
#endif

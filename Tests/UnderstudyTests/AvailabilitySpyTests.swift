//
//  AvailabilitySpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves once the compiler builds it when its protocol has `@available`:
/// the spy, the forwarding protocol and its extension carry it, under the protocol's `#if` when it
/// has one, so they build where the protocol builds. A requirement's own `@available` is on its
/// function in each.
@Suite("Generated doubles of protocols with @available")
struct AvailabilitySpyTests {
    @Test("A spy of a protocol with @available records calls")
    func availableSpyRecordsCalls() {
        let lighthouse = LighthouseSpy()

        lighthouse.flash(times: 4)

        let expectedTimes = [4]
        #expect(lighthouse.flashSpy.calls == expectedTimes)
    }

    @Test("A spy of a protocol whose @available is under an #if records calls")
    func spyRecordsCalls() {
        let almanac = AlmanacSpy()

        almanac.record(tide: 3)

        let expectedTides = [3]
        #expect(almanac.recordSpy.calls == expectedTides)
    }

    @Test("A spy of a protocol with an #if, #elseif and #else of attributes records calls")
    func spyUnderEveryBranchRecordsCalls() {
        let lamp = LampSpy()

        lamp.glow(level: 7)

        let expectedLevels = [7]
        #expect(lamp.glowSpy.calls == expectedLevels)
    }

    @Test("A spy of a protocol whose @available is under nested #if, beside an #if with none, records calls")
    func spyUnderNestedConditionsRecordsCalls() {
        let torch = TorchSpy()

        torch.burn(minutes: 5)

        let expectedMinutes = [5]
        #expect(torch.burnSpy.calls == expectedMinutes)
    }

    @Test("A spy of a deprecated protocol records calls in code that is deprecated too")
    @available(*, deprecated)
    func deprecatedSpyRecordsCalls() {
        let ledger = LedgerSpy()
        let quill = QuillSpy()

        ledger.note(entry: 2)
        quill.write(words: 9)

        let expectedEntries = [2]
        let expectedWords = [9]
        #expect(ledger.noteSpy.calls == expectedEntries)
        #expect(quill.writeSpy.calls == expectedWords)
    }

    @Test("A spy of a requirement whose @available message is a multiline string records calls")
    @available(*, deprecated)
    func multilineMessageSpyRecordsCalls() {
        let buoy = BuoySpy()

        buoy.bob(times: 8)

        let expectedTimes = [8]
        #expect(buoy.bobSpy.calls == expectedTimes)
    }

    @Test("A spy of a protocol obsoleted in a later version records calls")
    func obsoletedLaterSpyRecordsCalls() {
        let sextant = SextantSpy()

        sextant.sight(angle: 30)

        let expectedAngles = [30]
        #expect(sextant.sightSpy.calls == expectedAngles)
    }

    #if !os(tvOS)
        @Test("A spy of a protocol unavailable on another platform records calls here")
        func unavailableElsewhereSpyRecordsCalls() {
            let raft = RaftSpy()

            raft.drift(miles: 6)

            let expectedMiles = [6]
            #expect(raft.driftSpy.calls == expectedMiles)
        }
    #endif

    @Test("A spy of a protocol with @available that a child can't forward to records its init")
    func unforwardableSpyRecordsItsInit() async throws {
        try await KilnSpy.withFreshSpies {
            _ = KilnSpy(heat: 900)

            let expectedHeats = [900]
            #expect(KilnSpy.initSpy.calls == expectedHeats)
        }
        try await ForgeSpy.withFreshSpies {
            _ = ForgeSpy(coal: 4)

            let expectedCoal = [4]
            #expect(ForgeSpy.initSpy.calls == expectedCoal)
        }
    }

    @Test("A spy of a protocol a child can't forward to, whose @available is under an #if, records its init")
    func conditionalUnforwardableSpyRecordsItsInit() async throws {
        try await KettleSpy.withFreshSpies {
            _ = KettleSpy(water: 2)

            let expectedWater = [2]
            #expect(KettleSpy.initSpy.calls == expectedWater)
        }
    }

    @Test("A spy of a protocol with @available and a global actor records calls on that actor")
    @MainActor
    func globalActorSpyRecordsCalls() {
        let signal = SignalSpy()

        signal.wave(flags: 3)

        let expectedFlags = [3]
        #expect(signal.waveSpy.calls == expectedFlags)
    }

    @Test("A child's spy forwards to its parent's spy when both keep an #if @available")
    func childForwardsToParent() {
        let almanac = AlmanacSpy()
        let harbour = HarbourSpy(almanac: almanac)

        harbour.record(tide: 5)
        harbour.moor(boats: 2)

        let expectedTides = [5]
        let expectedBoats = [2]
        #expect(almanac.recordSpy.calls == expectedTides)
        #expect(harbour.moorSpy.calls == expectedBoats)
    }
}

/// A lighthouse that flashes, available where every test platform is.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
@GenerateSpies
private protocol Lighthouse {
    func flash(times: Int)
}

/// A kiln built at a heat: a protocol with an init, so a child's spy can't forward to its spy.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
@GenerateSpies
private protocol Kiln {
    init(heat: Int)
}

/// A forge named in backticks, built with some coal, that a child's spy can't forward to either.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
@GenerateSpies
private protocol `Forge` {
    init(coal: Int)
}

/// A kettle filled with some water, that a child's spy can't forward to: its `@available` sits
/// under an `#if`, and so does its spy's stand-in for forwarding.
#if compiler(>=6.0)
    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
#endif
@GenerateSpies
private protocol Kettle {
    init(water: Int)
}

/// A signal waved on the main actor: its spy carries the `@available`, then the actor.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
@MainActor
@GenerateSpies
private protocol Signal {
    func wave(flags: Int)
}

/// Records the tides a test checks.
#if compiler(>=6.0)
    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
#endif
@GenerateSpies
private protocol Almanac {
    func record(tide: Int)
}

/// A harbour that keeps an almanac and moors boats.
#if compiler(>=6.0)
    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
#endif
@GenerateSpies
private protocol Harbour: Almanac {
    func moor(boats: Int)
}

/// A lamp whose attributes differ on each platform: only the `@available` ones reach its spy.
#if os(macOS)
    @available(macOS 13, *)
#elseif os(iOS)
    @preconcurrency
#else
    @available(swift 5.9)
#endif
@GenerateSpies
private protocol Lamp {
    func glow(level: Int)
}

/// A torch whose `@available` sits two `#if` deep, beside an `#if` of other attributes: only the
/// `@available` reaches its spy, under both conditions.
#if os(macOS)
    #if compiler(>=6.0)
        @available(macOS 13, *)
    #else
        @preconcurrency
    #endif
#endif
#if DEBUG
    @preconcurrency
#endif
@GenerateSpies
private protocol Torch {
    func burn(minutes: Int)
}

/// A ledger kept the old way: its spy is deprecated with it.
@available(*, deprecated, message: "Keep notes in a journal")
@GenerateSpies
private protocol Ledger {
    func note(entry: Int)
}

/// A quill since renamed: its spy is deprecated with it, pointing at the new name.
@available(*, deprecated, renamed: "Pen")
@GenerateSpies
private protocol Quill {
    func write(words: Int)
}

/// A buoy whose requirement is deprecated with a message over several lines: the spy's copy of it
/// sits one level further in, and only builds when the message and its closing quotes move alike.
@GenerateSpies
private protocol Buoy {
    @available(
        *,
        deprecated,
        message: """
            Count the tide twice.
            """
    )
    func bob(times: Int)
}

/// A sextant obsoleted in a macOS far ahead: its spy is obsoleted with it.
@available(macOS, obsoleted: 99)
@GenerateSpies
private protocol Sextant {
    func sight(angle: Int)
}

// Swift 6.0 and 6.1 don't let the members of an unavailable extension use each other, so the
// forwarding extension of a protocol unavailable where it is built only builds from Swift 6.2.
#if compiler(>=6.2) || !os(tvOS)
    /// A raft unavailable on tvOS: so is its spy, which every other platform calls.
    @available(tvOS, unavailable)
    @GenerateSpies
    private protocol Raft {
        func drift(miles: Int)
    }
#endif

#if compiler(>=6.2)
    /// A wreck no code can use: its spy builds, unavailable with it, and nothing can call it.
    @available(*, unavailable)
    @GenerateSpies
    private protocol Wreck {
        func sink(depth: Int)
    }
#endif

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
/// has one, so they build where the protocol builds.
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

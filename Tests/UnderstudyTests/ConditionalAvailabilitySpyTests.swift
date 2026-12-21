//
//  ConditionalAvailabilitySpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves once the compiler builds it when its protocol's `@available`
/// sits under an `#if`: the spy, the forwarding protocol and its extension keep that `#if`, so
/// they build where the protocol builds.
@Suite("Generated doubles of protocols with @available under an #if")
struct ConditionalAvailabilitySpyTests {
    @Test("A spy of a protocol whose @available is under an #if records calls")
    func spyRecordsCalls() {
        let almanac = AlmanacSpy()

        almanac.record(tide: 3)

        let expectedTides = [3]
        #expect(almanac.recordSpy.calls == expectedTides)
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

/// Records the tides a test checks.
#if compiler(>=6.0)
    @available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *)
#endif
@GenerateSpies
private protocol Almanac {
    func record(tide: Int)
}

/// A harbour that keeps an almanac and moors boats.
#if compiler(>=6.0)
    @available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *)
#endif
@GenerateSpies
private protocol Harbour: Almanac {
    func moor(boats: Int)
}

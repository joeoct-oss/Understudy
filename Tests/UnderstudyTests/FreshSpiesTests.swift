//
//  FreshSpiesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// `.freshSpies(_:)` gives each test its own static spies, so tests that run in parallel never
/// see each other's calls or answers.
@Suite("Fresh static spies", .freshSpies(SpyBeacon.self))
struct FreshSpiesTests {
    @Test("Fresh spies give each test its own static spies, in its child tasks too", arguments: 0..<8)
    func freshSpiesGivesEachTestItsOwnStaticSpies(_ signal: Int) async {
        SpyBeacon.signalSpy.willReturn(signal)

        async let fromChildTask = SpyBeacon.signal()
        let fromTest = SpyBeacon.signal()

        #expect(await fromChildTask == signal)
        #expect(fromTest == signal)
        #expect(SpyBeacon.signalSpy.callCount == 2)
    }

    /// A trait can't name a spy class written next to a protocol, because Swift doesn't look
    /// into macro expansions from a macro's arguments, so the test asks the double itself.
    @Test("A protocol's spy gives fresh static spies to the block it runs", arguments: 0..<8)
    func protocolDoubleGivesFreshSpiesToTheBlockItRuns(_ signal: Int) async throws {
        try await BeaconSpy.withFreshSpies {
            BeaconSpy.signalSpy.willReturn(signal)

            let answer = BeaconSpy.signal()

            #expect(answer == signal)
            #expect(BeaconSpy.signalSpy.callCount == 1)
        }
    }

    @Test("A double that spells out the type of its fresh spies conforms to StaticSpies")
    func handWrittenDoubleGivesFreshSpiesToTheBlockItRuns() async throws {
        let double: any StaticSpies.Type = SpyFoghorn.self

        try await double.withFreshSpies {
            SpyFoghorn.blastsSpy.willReturn(3)

            #expect(SpyFoghorn.blastsSpy() == 3)
        }

        #expect(SpyFoghorn.blastsSpy.callCount == 0)
    }
}

/// `withFreshSpies` runs a test's body on the test's own actor, so the body can use what the test
/// has there.
@MainActor
@Suite("Fresh static spies on the main actor")
struct FreshSpiesOnTheMainActorTests {
    /// A count that can't leave the actor it is on.
    private final class SignalCount {
        // `var` because each test adds the signals it hears.
        var total: Int

        init() {
            total = 0
        }
    }

    private let heard: SignalCount

    init() {
        heard = SignalCount()
    }

    @Test("A test on the main actor runs its body with fresh spies there, and changes its own values")
    func mainActorTestRunsItsBodyOnItsActor() async throws {
        try await BeaconSpy.withFreshSpies {
            MainActor.assertIsolated()
            BeaconSpy.signalSpy.willReturn(4)
            heard.total += BeaconSpy.signal()
        }

        #expect(heard.total == 4)
    }

    @Test("The body stays on the main actor inside the fresh spies of two doubles")
    func bodyInsideTwoDoublesStaysOnTheMainActor() async throws {
        try await BeaconSpy.withFreshSpies {
            try await SpyFoghorn.withFreshSpies {
                MainActor.assertIsolated()
                BeaconSpy.signalSpy.willReturn(4)
                SpyFoghorn.blastsSpy.willReturn(3)
                heard.total += BeaconSpy.signal() + SpyFoghorn.blastsSpy()
            }
        }

        #expect(heard.total == 7)
    }
}

/// A double written by hand.
///
/// Conformances:
/// - `StaticSpies`, so `.freshSpies(_:)` and `withFreshSpies` give each test its own spy.
enum SpyFoghorn: StaticSpies {
    @TaskLocal static var blastsSpy = Spy<Void, Int>(returning: 0)

    static let withFreshSpies: FreshSpiesRun = runWithFreshSpies

    private nonisolated(nonsending) static func runWithFreshSpies(
        _ test: nonisolated(nonsending) () async throws -> Void
    ) async throws {
        try await $blastsSpy.withValue(Spy(returning: 0)) {
            try await test()
        }
    }
}

/// Sends a signal for the whole app, through a static member.
@GenerateSpies
protocol Beacon {
    static func signal() -> Int
}

/// A beacon whose static signal each test scripts.
///
/// Conformances:
/// - `Beacon`, so a test can pass its type where a beacon is expected.
@GenerateSpies
final class SpyBeacon: Beacon {
    @Spied static func signal() -> Int
}

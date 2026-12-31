//
//  FreshSpiesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if compiler(>=6.1)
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

    /// A double written by hand, with the closure type its author wrote before it had a name.
    ///
    /// Conformances:
    /// - `StaticSpies`, so `.freshSpies(_:)` and `withFreshSpies` give each test its own spy.
    enum SpyFoghorn: StaticSpies {
        #if hasFeature(NonisolatedNonsendingByDefault)
            // The type below means another one with the feature on.
            typealias Run = FreshSpiesRun
        #else
            typealias Run = @Sendable (_ test: () async throws -> Void) async throws -> Void
        #endif

        @TaskLocal static var blastsSpy = Spy<Void, Int>(returning: 0)

        static let withFreshSpies: Run = { test in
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
#endif

//
//  StaticSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Every double with static spies gives a test its own in a project with Approachable Concurrency
/// on, where a closure type written without its isolation means another type than Understudy's.
@Suite("Static spies with Approachable Concurrency")
struct StaticSpyTests {
    @Test("A protocol with a static function gets fresh spies", arguments: 0..<4)
    func protocolWithAStaticFunctionGetsFreshSpies(_ hour: Int) async throws {
        try await WallClockSpy.withFreshSpies {
            WallClockSpy.hourSpy.willReturn(hour)

            #expect(WallClockSpy.hour() == hour)
            #expect(WallClockSpy.hourSpy.callCount == 1)
        }
    }

    @Test("A class with a static function gets fresh spies", .freshSpies(SpyWallClock.self), arguments: 0..<4)
    func classWithAStaticFunctionGetsFreshSpies(_ hour: Int) {
        SpyWallClock.hourSpy.willReturn(hour)

        #expect(SpyWallClock.hour() == hour)
        #expect(SpyWallClock.hourSpy.callCount == 1)
    }

    @Test("A protocol that declares an init gets fresh spies", arguments: 0..<4)
    func protocolWithAnInitGetsFreshSpies(_ minutes: Int) async throws {
        let started = [minutes]

        try await EggTimerSpy.withFreshSpies {
            _ = EggTimerSpy(minutes: minutes)

            #expect(EggTimerSpy.initSpy.calls == started)
        }
    }
}

/// Tells the hour through a static member.
@GenerateSpies
protocol WallClock {
    static func hour() -> Int
}

/// A clock whose hour each test scripts.
///
/// Conformances:
/// - `WallClock`, so a test can pass its type where a clock is expected.
@GenerateSpies
final class SpyWallClock: WallClock {
    @Spied static func hour() -> Int
}

/// A timer the code under test creates itself.
@GenerateSpies
protocol EggTimer {
    init(minutes: Int)
}

//
//  WorkingFakeBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Testing
import Understudy

/// What a call with no script costs when it goes on to a working fake: on a class's double, on an
/// actor's, and on a static function.
@Suite("Spies in front of a working fake", .serialized)
struct WorkingFakeBenchmarks {
    /// The calls each run makes.
    private static let calls = 10_000

    /// Times a call the spy of a protocol passes on.
    @Test("A call passed on by a protocol's spy")
    func callPassedOnByAProtocolsSpy() async {
        let name = "A call a protocol's spy passes on to a working fake"
        await Measure.time("Spies", name, count: Self.calls, unit: "ns") {
            let double: any Kiosk = KioskSpy(forwardingTo: WorkingKiosk())
            for call in 0..<Self.calls {
                _ = double.price(of: call)
            }
        }
    }

    /// Times a call an actor's spy passes on to a working actor.
    @Test("A call passed on by an actor's spy")
    func callPassedOnByAnActorsSpy() async {
        let name = "A call an actor's spy passes on to a working actor"
        await Measure.time("Spies", name, count: Self.calls, unit: "ns") {
            let double = VaultSpy(forwardingTo: WorkingVault())
            for call in 0..<Self.calls {
                _ = await double.value(of: call)
            }
        }
    }

    /// Times a static call passed on to a working type.
    @Test("A static call passed on to a working type")
    func staticCallPassedOn() async throws {
        try await CurrencySpy.withFreshSpies {
            CurrencySpy.forwardStatics(to: WorkingCurrency.self)
            let name = "A static call passed on to a working type"
            await Measure.time("Spies", name, count: Self.calls, unit: "ns") {
                CurrencySpy.rateSpy.reset()
                for call in 0..<Self.calls {
                    _ = CurrencySpy.rate(of: call)
                }
            }
        }
    }
}

/// A stand with prices.
@GenerateSpies
private protocol Kiosk {
    func price(of item: Int) -> Int
}

/// A stand that works.
private struct WorkingKiosk: Kiosk {
    func price(of item: Int) -> Int {
        item + 1
    }
}

/// A store of values on an actor.
@GenerateSpies
private protocol Vault: Actor {
    func value(of item: Int) -> Int
}

/// A store that works.
private actor WorkingVault: Vault {
    func value(of item: Int) -> Int {
        item + 1
    }
}

/// A currency with rates every shop shares.
@GenerateSpies
private protocol Currency {
    static func rate(of year: Int) -> Int
}

/// A currency that works.
private enum WorkingCurrency: Currency {
    static func rate(of year: Int) -> Int {
        year + 1
    }
}

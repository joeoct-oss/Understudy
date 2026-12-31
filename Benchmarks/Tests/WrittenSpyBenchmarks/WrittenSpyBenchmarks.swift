//
//  WrittenSpyBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Testing
import Understudy

/// What a call costs through the code the macros write, with no working fake behind it: the call
/// most tests make.
@Suite("Written spies", .serialized)
struct WrittenSpyBenchmarks {
    /// The calls each run makes.
    private static let calls = 10_000

    /// Times a call on the spy written next to a protocol.
    @Test("A call through the spy written for a protocol")
    func callOnAProtocolsSpy() async {
        let name = "A call through the spy written for a protocol"
        await Measure.time("Spies", name, count: Self.calls, unit: "ns") {
            let double: any Shop = ShopSpy()
            for call in 0..<Self.calls {
                _ = double.price(of: call)
            }
        }
    }

    /// Times a call that a child's spy answers through its parent's.
    @Test("An inherited call through the spy written for a child protocol")
    func inheritedCallOnAChildsSpy() async {
        let name = "An inherited call through the spy written for a child protocol"
        await Measure.time("Spies", name, count: Self.calls, unit: "ns") {
            let double: any Bookshop = BookshopSpy(shop: ShopSpy())
            for call in 0..<Self.calls {
                _ = double.price(of: call)
            }
        }
    }

    /// Times a call on a `@Spied` function of a class.
    @Test("A call on a @Spied function of a class")
    func callOnAClassDouble() async {
        await Measure.time("Spies", "A call on a `@Spied` function of a class", count: Self.calls, unit: "ns") {
            let double: any Shop = SpyShop()
            for call in 0..<Self.calls {
                _ = double.price(of: call)
            }
        }
    }
}

/// A shop with prices.
@GenerateSpies
private protocol Shop {
    func price(of item: Int) -> Int
}

/// A shop that inherits every requirement of `Shop`.
@GenerateSpies
private protocol Bookshop: Shop {
    func shelve()
}

/// The shop's double, written by hand but for its spies.
@GenerateSpies
private final class SpyShop: Shop {
    @Spied func price(of item: Int) -> Int
}

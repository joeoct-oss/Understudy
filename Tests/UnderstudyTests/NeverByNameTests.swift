//
//  NeverByNameTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The macros read a `rethrows` function's closures by how their types are written, since a macro
/// sees no types: a closure that throws `Never` throws nothing only when it says `Never`, and a
/// closure is optional only when it says `Optional` or `?`. These tests pin that reading for the
/// spellings it gets wrong, so a change to it shows up here.
@Suite("Closures read by the names of their types")
struct NeverByNameTests {
    @Test("A closure that throws Swift's Never under another name is dropped and never called")
    func neverUnderAnotherNameIsDropped() {
        let courier = ByName.CourierSpy()

        // No `try`: Swift knows `Nothing` is `Never`, so neither closure throws.
        courier.deliver(
            "parcel",
            { Issue.record("the spy called the work") },
            then: { Issue.record("the spy called done") }
        )

        // Only the parcel is recorded: a recorded `done` would make each call a tuple.
        let onlyTheParcel = ["parcel"]
        #expect(courier.deliverSpy.calls == onlyTheParcel)
    }

    // Recording a closure that throws a typed error needs the runtime support for typed throws
    // function types that Apple's platforms gained in their 2024 releases.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test("A closure that throws a type of its own named Never is recorded, as one that throws nothing")
    func ownTypeNamedNeverIsRecorded() async throws {
        let keeper = ByNameKeeping.KeeperSpy()

        try await confirmation("the recorded closure runs", expectedCount: 1) { doneRan in
            // `try`: this `Never` is an error of the test's own, so the closure can throw.
            try keeper.hold({ }, then: { () throws(ByName.Never) in doneRan() })

            #expect(keeper.holdSpy.callCount == 1)
            let recorded = try #require(keeper.holdSpy.calls.first)
            try recorded()
        }
    }

    @Test("A closure held in a type of its own named Optional is dropped like an optional closure")
    func ownTypeNamedOptionalIsDropped() {
        let courier = ByName.CourierSpy()

        courier.pass("parcel", { Issue.record("the spy called the work") }, next: ByName.Optional { })

        // Only the parcel is recorded: a recorded `next` would make each call a tuple.
        let onlyTheParcel = ["parcel"]
        #expect(courier.passSpy.calls == onlyTheParcel)
    }
}

/// Swift's `Never` under another name, which the macros can't see through.
private typealias Nothing = Swift.Never

/// Types named like Swift's `Never` and `Optional`, and a protocol whose spy sees them.
private enum ByName {
    /// An error named like Swift's `Never`, which the macros take for it.
    ///
    /// Conformances:
    /// - `Error`, so a closure can throw it.
    enum Never: Error {
        case stopped
    }

    /// A box named like Swift's `Optional`, which the macros take for it.
    struct Optional<Wrapped> {
        let value: Wrapped
    }

    /// Delivers work, then tells whoever asked, throwing only what the work throws.
    @GenerateSpies
    protocol Courier {
        func deliver(
            _ parcel: String,
            _ work: () throws -> Void,
            then done: @escaping () throws(Nothing) -> Void
        ) rethrows
        // `Optional` here is the box above, not Swift's, so the shorthand would change the type.
        // swiftlint:disable syntactic_sugar
        // swift-format-ignore: UseShorthandTypeNames
        func pass(_ parcel: String, _ work: () throws -> Void, next: Optional<() throws -> Void>) rethrows
        // swiftlint:enable syntactic_sugar
    }
}

/// A protocol whose spy records a closure that throws the error named like Swift's `Never`.
///
/// It lives apart from ``ByName`` so that only it needs the newer platforms: its spy stores a
/// closure that throws a typed error, which older Apple runtimes can't describe.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private enum ByNameKeeping {
    /// The error named like Swift's `Never`, so the requirement below can write it as `Never`.
    typealias Never = ByName.Never

    /// Keeps work to run later, throwing only what the work throws.
    @GenerateSpies
    protocol Keeper {
        func hold(_ work: () throws -> Void, then done: @escaping () throws(Never) -> Void) rethrows
    }
}

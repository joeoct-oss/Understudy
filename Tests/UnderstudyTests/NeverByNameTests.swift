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

    @Test("A closure that throws a type of its own named Never is recorded, as one that throws nothing")
    func ownTypeNamedNeverIsRecorded() async throws {
        let courier = ByName.CourierSpy()

        try await confirmation("the recorded closure runs", expectedCount: 1) { doneRan in
            // `try`: this `Never` is an error of the test's own, so the closure can throw.
            try courier.hold({ }, then: { () throws(ByName.Never) in doneRan() })

            #expect(courier.holdSpy.callCount == 1)
            let recorded = try #require(courier.holdSpy.calls.first)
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
        func hold(_ work: () throws -> Void, then done: @escaping () throws(Never) -> Void) rethrows
        // `Optional` here is the box above, not Swift's, so the shorthand would change the type.
        // swiftlint:disable syntactic_sugar
        // swift-format-ignore: UseShorthandTypeNames
        func pass(_ parcel: String, _ work: () throws -> Void, next: Optional<() throws -> Void>) rethrows
        // swiftlint:enable syntactic_sugar
    }
}

//
//  SampleValuesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySamples

/// The numbered values the code `@Sample` writes gives each value in a list of samples.
@Suite("Sample values")
struct SampleValuesTests {
    /// A place in a list and the UUID it gets.
    ///
    /// Conformances:
    /// - `Sendable`, so Swift Testing can pass it to the test as an argument; it holds only an
    ///   `Int` and a `String`.
    /// - `CustomTestStringConvertible`, so each test case is named by its place.
    struct NumberedUUID: Sendable, CustomTestStringConvertible {
        let place: Int
        let uuidString: String

        var testDescription: String {
            "place \(place)"
        }
    }

    static let numberedUUIDs = [
        NumberedUUID(place: 1, uuidString: "00000000-0000-0000-0000-000000000001"),
        NumberedUUID(place: 2, uuidString: "00000000-0000-0000-0000-000000000002"),
        NumberedUUID(place: 10, uuidString: "00000000-0000-0000-0000-00000000000A"),
        NumberedUUID(place: 255, uuidString: "00000000-0000-0000-0000-0000000000FF"),
    ]

    @Test("A numbered UUID ends in its number, in hex", arguments: numberedUUIDs)
    func numberedUUIDEndsInItsNumber(numbered: NumberedUUID) throws {
        let expected = try #require(UUID(uuidString: numbered.uuidString))

        let uuid = SampleValues.uuid(numbered: numbered.place)

        #expect(uuid == expected)
    }

    @Test("A number as long as twelve hex digits fills them")
    func numberOfTwelveHexDigitsFillsThem() throws {
        // `Int64` first, since `Int` has 32 bits on watchOS, where the tests build but don't run.
        let largestTwelveDigitNumber = try #require(Int(exactly: Int64(0xFFFF_FFFF_FFFF)))
        let expected = try #require(UUID(uuidString: "00000000-0000-0000-0000-FFFFFFFFFFFF"))

        let uuid = SampleValues.uuid(numbered: largestTwelveDigitNumber)

        #expect(uuid == expected)
    }

    @Test("A number too long for twelve hex digits still gets its own UUID")
    func numberPastTwelveHexDigitsGetsItsOwnUUID() throws {
        // `Int64` first, since `Int` has 32 bits on watchOS, where the tests build but don't run.
        let thirteenDigitNumber = try #require(Int(exactly: Int64(0x1_0000_0000_0002)))
        let expected = try #require(UUID(uuidString: "00000000-0000-0000-0001-000000000002"))

        let uuid = SampleValues.uuid(numbered: thirteenDigitNumber)

        #expect(uuid == expected)
    }

    @Test("A negative number gets the UUID of its 64-bit pattern")
    func negativeNumberGetsTheUUIDOfItsBitPattern() throws {
        let expected = try #require(UUID(uuidString: "00000000-0000-0000-FFFF-FFFFFFFFFFFF"))

        let uuid = SampleValues.uuid(numbered: -1)

        #expect(uuid == expected)
    }

    @Test("The smallest and the largest number get the UUIDs of their 64-bit patterns")
    func extremeNumbersGetTheUUIDsOfTheirBitPatterns() throws {
        // `Int64` first, since `Int` has 32 bits on watchOS, where the tests build but don't run.
        let smallest = try #require(Int(exactly: Int64.min))
        let largest = try #require(Int(exactly: Int64.max))
        let expectedSmallest = try #require(UUID(uuidString: "00000000-0000-0000-8000-000000000000"))
        let expectedLargest = try #require(UUID(uuidString: "00000000-0000-0000-7FFF-FFFFFFFFFFFF"))

        let smallestUUID = SampleValues.uuid(numbered: smallest)
        let largestUUID = SampleValues.uuid(numbered: largest)

        #expect(smallestUUID == expectedSmallest)
        #expect(largestUUID == expectedLargest)
    }

    @Test("The same number gives the same UUID on every call")
    func sameNumberGivesTheSameUUID() {
        let first = SampleValues.uuid(numbered: 7)

        let second = SampleValues.uuid(numbered: 7)

        #expect(first == second)
    }
}

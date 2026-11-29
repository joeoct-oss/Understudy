//
//  CallCountRangeTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// An expectation can take a range of calls instead of an exact number: `verify` reports a count
/// outside it with the range in words, and a call the range accepts is expected.
@Suite("Call-count ranges")
struct CallCountRangeTests {
    /// Call counts a lower-bounded range from 1 accepts.
    static let someCallCounts = [1, 3]

    /// Ranges that start at zero, or below it, and end at 1.
    static let rangesFromZeroOrBelow = [0...1, -2...1]

    /// One range of each standard type with no count of calls in it.
    static let emptyRanges = [
        CountRange.halfOpen(5..<5), .upTo(..<0), .upTo(..<(-1)), .closed(-3...(-1)), .through(...(-1)),
    ]

    @Test("A lower-bounded range is met by one call and by more", arguments: Self.someCallCounts)
    func lowerBoundedRangeIsMetByOneAndMore(callCount: Int) {
        let spy = Spy<Int, Void>()
        spy.expect(7, times: 1...)

        for _ in 0..<callCount {
            spy(7)
        }
        let problems = spy.verify()

        #expect(problems.isEmpty)
    }

    @Test("A lower-bounded range with no calls reports what it wanted, in words")
    func lowerBoundedRangeReportsNoCalls() {
        let spy = Spy<Int, Void>()
        spy.expect(7, times: 1...)

        let problems = reported(by: spy)

        let expected = ["expected at least 1 call with 7, got 0 calls"]
        #expect(problems == expected)
    }

    @Test("A range with a condition reports a count above it, in words")
    func rangeWithConditionReportsCountAboveIt() {
        let spy = Spy<Int, Void>()
        spy.expect(times: 1...5, where: { productID in productID > 100 })

        for productID in 101...106 {
            spy(productID)
        }
        let problems = reported(by: spy)

        let expected = ["expected between 1 and 5 calls with a matching input, got 6 calls"]
        #expect(problems == expected)
    }

    @Test("Every range type reads as the counts it holds")
    func everyRangeTypeHasWords() {
        let atMostThree = Spy<Int, Void>()
        let atMostTwo = Spy<Int, Void>()
        let betweenOneAndFour = Spy<Int, Void>()
        let atLeastTwo = Spy<Int, Void>()
        let exactlyThree = Spy<Int, Void>()
        atMostThree.expect(times: ...3)
        atMostTwo.expect(times: ..<3)
        betweenOneAndFour.expect(times: 1..<5)
        atLeastTwo.expect(times: 2...)
        exactlyThree.expect(times: 3...3)

        for _ in 0..<5 {
            atMostThree(1)
            atMostTwo(1)
            betweenOneAndFour(1)
        }
        atLeastTwo(1)
        exactlyThree(1)
        let problems = [atMostThree, atMostTwo, betweenOneAndFour, atLeastTwo, exactlyThree].flatMap(reported)

        let expected = [
            "expected at most 3 calls with a matching input, got 5 calls",
            "expected at most 2 calls with a matching input, got 5 calls",
            "expected between 1 and 4 calls with a matching input, got 5 calls",
            "expected at least 2 calls with a matching input, got 1 call",
            "expected 3 calls with a matching input, got 1 call",
        ]
        #expect(problems == expected)
    }

    @Test("A range that starts at zero or below reads as at most its top", arguments: Self.rangesFromZeroOrBelow)
    func rangeFromZeroOrBelowReadsAsAtMost(range: ClosedRange<Int>) {
        let spy = Spy<Int, Void>()
        spy.expect(times: range)

        spy(1)
        spy(2)
        let problems = reported(by: spy)

        let expected = ["expected at most 1 call with a matching input, got 2 calls"]
        #expect(problems == expected)
    }

    @Test("A range that holds only zero reads as 0 calls")
    func rangeOfOnlyZeroReadsAsNoCalls() {
        let spy = Spy<Int, Void>()
        spy.expect(1, times: 0...0)

        spy(1)
        let problems = reported(by: spy)

        let expected = ["expected 0 calls with 1, got 1 call"]
        #expect(problems == expected)
    }

    @Test("A call a range accepts is expected, so a strict spy doesn't report it")
    func callARangeAcceptsIsNotUnexpected() {
        let spy = Spy<Int, Void>()
        spy.expect(7, times: ...2)
        spy.expect(times: 1..., where: { productID in productID > 100 })

        spy(7)
        spy(101)
        spy(3)
        let problems = reported(by: spy)

        let expected = ["unexpected call with 3"]
        #expect(problems == expected)
    }

    @Test("Zero or more allows the calls without asking for any")
    func zeroOrMoreAllowsCallsWithoutAskingForAny() {
        let called = Spy<Int, Void>()
        let notCalled = Spy<Int, Void>()
        called.expect(7, times: 0...)
        notCalled.expect(7, times: 0...)

        called(7)
        called(7)
        let problems = called.verify() + notCalled.verify()

        #expect(problems.isEmpty)
    }

    @Test("A range with no count in it is reported, and the test keeps running", arguments: Self.emptyRanges)
    func emptyRangeIsReportedWithoutATrap(range: CountRange) {
        let spy = Spy<Int, Void>()
        range.expect(on: spy)

        spy(1)
        let problems = reported(by: spy)

        let expected = ["expected a range of calls with no count in it"]
        #expect(problems == expected)
    }

    @Test("A range type of its own is met by the counts it contains, and named as written when not")
    func rangeTypeOfItsOwnIsNamedAsWritten() {
        let evenTimes = Spy<Int, Void>()
        let oddTimes = Spy<Int, Void>()
        evenTimes.expect(times: EvenCounts())
        oddTimes.expect(times: EvenCounts())

        evenTimes(1)
        evenTimes(2)
        oddTimes(1)
        let problems = evenTimes.verify() + reported(by: oddTimes)

        let expected = ["expected a number of calls in an even number with a matching input, got 1 call"]
        #expect(problems == expected)
    }

    @Test("A throwing spy takes ranges with an input and with a condition")
    func throwingSpyTakesRanges() throws {
        let loader = ThrowingSpy<String, Int>(returning: 0)
        loader.expect("/settings", times: ...1)
        loader.expect(times: 2..., where: { path in path.hasPrefix("/cache") })

        _ = try loader("/settings")
        _ = try loader("/settings")
        _ = try loader("/cache/1")
        // `var` because `withKnownIssue`'s body sets it.
        var problems: [String] = []
        withKnownIssue {
            problems = loader.verify()
        }

        let expected = [
            "expected at most 1 call with /settings, got 2 calls",
            "expected at least 2 calls with a matching input, got 1 call",
        ]
        #expect(problems == expected)
    }

    @Test("A throwing spy's range with no condition counts every call")
    func throwingSpyRangeWithNoConditionCountsEveryCall() throws {
        let loader = ThrowingSpy<String, Int>(returning: 0)
        loader.expect(times: 1...)

        _ = try loader("/settings")
        _ = try loader("/cache/1")
        let problems = loader.verify()

        #expect(problems.isEmpty)
    }

    @Test("An exact count beside a range keeps its words, and a variable count picks the exact form")
    func exactCountKeepsItsWords() {
        let spy = Spy<Int, Void>()
        let expectedCount = 2
        spy.expect(7, times: expectedCount)
        spy.expect(times: 1...)

        spy(7)
        let problems = reported(by: spy)

        let expected = ["expected 2 calls with 7, got 1 call"]
        #expect(problems == expected)
    }

    /// What `spy.verify()` reports, as a known issue, since each test here expects one.
    private func reported(by spy: Spy<Int, Void>) -> [String] {
        // `var` because `withKnownIssue`'s body sets it.
        var problems: [String] = []
        withKnownIssue {
            problems = spy.verify()
        }
        return problems
    }
}

/// A range of each standard type, so one parameterized test can try them all.
///
/// Conformances:
/// - `Sendable`, because Swift Testing passes test arguments across tasks.
/// - `CustomTestStringConvertible`, so each case reads as its range in the test report.
enum CountRange: Sendable, CustomTestStringConvertible {
    /// A range like `5..<5`.
    case halfOpen(Range<Int>)
    /// A range like `..<0`.
    case upTo(PartialRangeUpTo<Int>)
    /// A range like `-3...(-1)`.
    case closed(ClosedRange<Int>)
    /// A range like `...(-1)`.
    case through(PartialRangeThrough<Int>)

    /// The range as written, such as `..<0`, so each case reads as its range in the report.
    var testDescription: String {
        switch self {
        case .halfOpen(let range):
            "\(range)"
        case .upTo(let range):
            "..<\(range.upperBound)"
        case .closed(let range):
            "\(range)"
        case .through(let range):
            "...\(range.upperBound)"
        }
    }

    /// Expects calls in the range on `spy`.
    func expect(on spy: Spy<Int, Void>) {
        switch self {
        case .halfOpen(let range):
            spy.expect(times: range)
        case .upTo(let range):
            spy.expect(times: range)
        case .closed(let range):
            spy.expect(times: range)
        case .through(let range):
            spy.expect(times: range)
        }
    }
}

/// A range type of a test's own, holding every even count, whose bounds a spy can't read.
///
/// Conformances:
/// - `RangeExpression`, so an expectation takes it as a range of calls.
/// - `Sendable`, because an expectation keeps its range.
/// - `CustomStringConvertible`, so a report names it in words.
struct EvenCounts: RangeExpression, Sendable, CustomStringConvertible {
    var description: String {
        "an even number"
    }

    func relative<Counts: Collection>(to collection: Counts) -> Range<Int> where Counts.Index == Int {
        collection.startIndex..<collection.endIndex
    }

    func contains(_ element: Int) -> Bool {
        element.isMultiple(of: 2)
    }
}

//
//  CallCount.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// How many calls an expectation wants: a test of a call count, and how a report says it.
///
/// One check serves both forms of `expect`, an exact `times: Int` and a range, so a report reads
/// the same for both: "expected 2 calls with 7, got 1 call", "expected at least 1 call with 7,
/// got 0 calls".
///
/// Conformances:
/// - `Sendable`, because it holds only a `Sendable` test and its words.
struct CallCount: Sendable {
    /// Whether a number of calls is one the expectation wants.
    private let accepts: @Sendable (Int) -> Bool

    /// The counts in words, such as "1 call" or "between 1 and 5 calls"; `nil` when no count is
    /// in the range, such as `5..<5`, which no number of calls can meet.
    let words: String?

    /// Creates a check from its test and words.
    private init(accepts: @escaping @Sendable (Int) -> Bool, words: String?) {
        self.accepts = accepts
        self.words = words
    }

    /// Any number of calls in `range`, in words from its bounds: `1...` reads "at least 1 call",
    /// `...3` "at most 3 calls", `1..<5` "between 1 and 4 calls". A range type other than the
    /// standard library's five is named as written, since its bounds can't be read.
    init(_ range: some RangeExpression<Int> & Sendable) {
        self.init(accepts: { count in range.contains(count) }, words: Self.words(of: range))
    }

    /// Exactly `times` calls, as 1.0's `expect` asked, with its words unchanged: "1 call",
    /// "3 calls". A negative `times` is kept as written, so it reads "-1 calls" and is never met.
    static func exactly(_ times: Int) -> CallCount {
        CallCount(accepts: { count in count == times }, words: calls(times))
    }

    /// "1 call" or "n calls".
    static func calls(_ count: Int) -> String {
        count == 1 ? "1 call" : "\(count) calls"
    }

    /// The counts `range` holds, in words; `nil` when it holds no count of calls.
    private static func words(of range: some RangeExpression<Int>) -> String? {
        switch range {
        case let closed as ClosedRange<Int>:
            return words(lowest: closed.lowerBound, highest: closed.upperBound)
        case let halfOpen as Range<Int>:
            return words(lowest: halfOpen.lowerBound, below: halfOpen.upperBound)
        case let from as PartialRangeFrom<Int>:
            return words(lowest: from.lowerBound, highest: nil)
        case let through as PartialRangeThrough<Int>:
            return words(lowest: 0, highest: through.upperBound)
        case let upTo as PartialRangeUpTo<Int>:
            return words(lowest: 0, below: upTo.upperBound)
        default:
            return wordsNaming(range)
        }
    }

    /// The words for a range whose bounds can't be read: the range as it describes itself.
    private static func wordsNaming(_ range: some RangeExpression<Int>) -> String {
        "a number of calls in \(range)"
    }

    /// The words for every count from `lowest` up to, but not including, `upperBound`. Checks
    /// for no count before taking one off `upperBound`, so `Int.min` can't overflow.
    private static func words(lowest: Int, below upperBound: Int) -> String? {
        upperBound <= max(lowest, 0) ? nil : words(lowest: lowest, highest: upperBound - 1)
    }

    /// The words for every count from `lowest` to `highest`, both included, with no upper bound
    /// when `highest` is `nil`; `nil` when no count of calls, which is never negative, is in it.
    private static func words(lowest: Int, highest: Int?) -> String? {
        let fewest = max(lowest, 0)
        guard let highest else {
            return fewest == 0 ? "any number of calls" : "at least \(calls(fewest))"
        }
        guard highest >= fewest else {
            return nil
        }
        if highest == fewest {
            return calls(fewest)
        }
        return fewest == 0 ? "at most \(calls(highest))" : "between \(fewest) and \(highest) calls"
    }

    /// Whether `count` calls meet the expectation. A range with no count in it is never met.
    func isMet(by count: Int) -> Bool {
        words != nil && accepts(count)
    }

    /// The report of an expectation of `description` calls that `count` calls didn't meet.
    func problem(got count: Int, with description: String) -> String {
        guard let words else {
            return "expected a range of calls with no count in it"
        }
        return "expected \(words) with \(description), got \(Self.calls(count))"
    }
}

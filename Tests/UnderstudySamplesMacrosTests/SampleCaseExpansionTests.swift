//
//  SampleCaseExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// What a person writing `@SampleCase` sees from the macros: a mark on one case of a `@Sample` enum
/// is accepted, and a mark that can't be used is refused at the mark, with what to do instead.
/// Which case the sample is, is tested where the compiler builds it, in `EnumSampleTests`.
@Suite("@SampleCase accepts a mark it can use and explains one it can't")
struct SampleCaseExpansionTests {
    /// A source whose `@SampleCase` mark must be refused, with the whole message and where it
    /// points.
    struct RefusedMark: CustomTestStringConvertible, Sendable {
        let name: String
        let source: String
        let message: String
        let line: Int
        let column: Int

        var testDescription: String {
            name
        }
    }

    /// What `@Sample` says when the marked case is one `sample()` would skip.
    private static let markedCaseCannotBeReturned =
        "@Sample: mark a case sample() can return: one outside '#if', with no '@available' mark, "
        + "that doesn't hold the enum, such as a case with no values"

    /// Each place a mark can stand: a case with values after the first, a mark or an enum's
    /// `@Sample` written with its module's name or in backticks, a case of an enum nested in
    /// another type, and a case beside an `#if` with an empty clause and a member that isn't a
    /// case.
    static let acceptedMarks: [SampleExpansionTests.Accepted] = [
        SampleExpansionTests.Accepted(
            name: "a case with values after the first",
            source: """
                @Sample
                enum Payment {
                    case pending
                    @SampleCase case paid(receiptNumber: String, amount: Decimal)
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a mark written with its module's name",
            source: """
                @Sample
                enum Theme {
                    case light
                    @UnderstudySamples.SampleCase case dark
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a case of an enum whose @Sample is written with its module's name",
            source: """
                @UnderstudySamples.Sample
                enum Theme {
                    case light
                    @SampleCase case dark
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a case of an enum whose @Sample is written in backticks",
            source: """
                @`Sample`
                enum Theme {
                    case light
                    @SampleCase case dark
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a case beside an #if with an empty clause and a member that isn't a case",
            source: """
                @Sample
                enum Mode {
                    @SampleCase case light
                    #if DEBUG
                    case debug
                    #else
                    #endif
                    static let name = "mode"
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a case of an enum nested in a struct",
            source: """
                struct Order {
                    @Sample
                    enum State {
                        case open
                        @SampleCase case closed
                    }
                }
                """
        ),
    ]

    static let refusedMarks: [RefusedMark] = [
        RefusedMark(
            name: "a second mark",
            source: """
                @Sample
                enum Payment {
                    @SampleCase case pending
                    @SampleCase case paid
                }
                """,
            message: "@Sample: mark only one case with @SampleCase, because sample() returns one case; "
                + "remove this mark or the first one",
            line: 4,
            column: 5
        ),
        RefusedMark(
            name: "a second mark inside #if",
            source: """
                @Sample
                enum Payment {
                    @SampleCase case pending
                    #if DEBUG
                    @SampleCase case preview
                    #endif
                }
                """,
            message: "@Sample: mark only one case with @SampleCase, because sample() returns one case; "
                + "remove this mark or the first one",
            line: 5,
            column: 5
        ),
        RefusedMark(
            name: "a second mark written in backticks",
            source: """
                @Sample
                enum Payment {
                    @SampleCase case pending
                    @`SampleCase` case paid
                }
                """,
            message: "@Sample: mark only one case with @SampleCase, because sample() returns one case; "
                + "remove this mark or the first one",
            line: 4,
            column: 5
        ),
        RefusedMark(
            name: "a mark on a line that declares several cases",
            source: """
                @Sample
                enum Payment {
                    case pending
                    @SampleCase case paid, refunded
                }
                """,
            message: "@Sample: declare the marked case on its own line, such as '@SampleCase case paid', "
                + "because the mark marks every case its line declares",
            line: 4,
            column: 5
        ),
        RefusedMark(
            name: "a mark on a case that holds the enum",
            source: """
                @Sample
                indirect enum Chain {
                    @SampleCase case link(Chain)
                    case end
                }
                """,
            message: markedCaseCannotBeReturned,
            line: 3,
            column: 5
        ),
        RefusedMark(
            name: "a mark on a case marked @available",
            source: """
                @Sample
                enum Release {
                    @SampleCase @available(*, unavailable) case withdrawn
                    case ready
                }
                """,
            message: markedCaseCannotBeReturned,
            line: 3,
            column: 5
        ),
        RefusedMark(
            name: "a mark on a case inside #if",
            source: """
                @Sample
                enum Release {
                    case ready
                    #if DEBUG
                    @SampleCase case preview
                    #endif
                }
                """,
            message: markedCaseCannotBeReturned,
            line: 5,
            column: 5
        ),
        RefusedMark(
            name: "a mark on a property",
            source: """
                struct Order {
                    @SampleCase let id: Int
                }
                """,
            message: "@SampleCase: attach it to an enum case, the one the enum's sample() returns",
            line: 2,
            column: 5
        ),
        RefusedMark(
            name: "a mark on a case of an enum without @Sample",
            source: """
                enum Theme {
                    case light
                    @SampleCase case dark
                }
                """,
            message: "@SampleCase: add @Sample to the enum, because only @Sample reads this mark",
            line: 3,
            column: 5
        ),
    ]

    /// Neither macro reports a problem. That the marked case is the sample is tested where the
    /// compiler builds it, which also expands an `@Sample` written with its module's name.
    @Test("SampleCase accepts a mark on one case of a Sample enum", arguments: acceptedMarks)
    func acceptsAMarkItCanUse(_ sample: SampleExpansionTests.Accepted) {
        let (expanded, diagnostics) = SampleExpansion.expand(sample.source)

        #expect(diagnostics.isEmpty)
        #expect(!expanded.hasError)
    }

    @Test("SampleCase refuses a mark it can't use, at the mark", arguments: refusedMarks)
    func refusesAMarkItCannotUse(_ sample: RefusedMark) {
        let (_, diagnostics) = SampleExpansion.expand(sample.source)

        let expected = ["\(sample.line):\(sample.column): understudy.error: \(sample.message)"]
        #expect(diagnostics == expected)
    }
}

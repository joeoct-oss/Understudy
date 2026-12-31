//
//  EnumSampleExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// What a person writing `@Sample` on an enum sees from the macro: every enum it can write a sample
/// for is accepted, the sample is in debug builds only and as visible as the enum, and an enum it
/// can't write one for is refused at the attribute, with what to do instead. Which case the sample
/// is, is tested where the compiler builds it, in `EnumSampleTests`.
@Suite("@Sample on an enum accepts what it can write and explains what it can't")
struct EnumSampleExpansionTests {
    /// What the macro says when an enum has cases but none it can return.
    private static let noCaseToReturn =
        "give the enum a case sample() can return: one outside '#if', with no '@available' mark, "
        + "that doesn't hold the enum, such as a case with no values"

    /// Each way an enum is declared, and the access level its sample must have.
    static let enumVisibilities: [(declaration: String, access: String?)] = [
        ("public enum", "public"),
        ("package enum", "package"),
        ("enum", nil),
        ("private enum", nil),
    ]

    /// Each shape of enum case the macro reads: plain cases, several on one line, labelled,
    /// unlabelled and defaulted values, and cases that hold the enum, which it skips.
    static let acceptedEnums: [SampleExpansionTests.Accepted] = [
        SampleExpansionTests.Accepted(
            name: "plain cases, several on one line",
            source: """
                @Sample
                enum Shipping {
                    case standard, express
                    case pickup
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "labelled, unlabelled and defaulted values",
            source: """
                @Sample
                enum Payment {
                    case card(_ number: String, expiry: Date, Decimal, attempts: Int = 3, seller: Seller)
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "cases that hold the enum before one that doesn't",
            source: """
                @Sample
                enum `Node` {
                    indirect case wrapped(Int)
                    case child(Node)
                    case boxed(Box<Self>)
                    case pair(first: Node = .empty, Catalog.Node, Node.Payload, parent: Node?, children: [Node])
                    case empty
                }
                """
        ),
    ]

    static let refused: [SampleExpansionTests.Refused] = [
        SampleExpansionTests.Refused(
            name: "an enum with no case",
            source: """
                @Sample
                enum Nothing {
                    static let name = "never"
                }
                """,
            message: "give the enum a case, because sample() returns one of its cases",
            line: 1,
            column: 1
        ),
        SampleExpansionTests.Refused(
            name: "an enum whose every case holds the enum",
            source: """
                @Sample
                indirect enum Tree {
                    case leaf(Leaf)
                    case node(Tree, Self)
                }
                """,
            message: noCaseToReturn,
            line: 1,
            column: 1
        ),
        SampleExpansionTests.Refused(
            name: "an enum whose only case is inside #if",
            source: """
                @Sample
                enum Mode {
                    #if DEBUG
                    case debug
                    #endif
                }
                """,
            message: noCaseToReturn,
            line: 1,
            column: 1
        ),
        SampleExpansionTests.Refused(
            name: "an enum with no case, whose #if holds a switch",
            source: """
                @Sample
                enum Mode {
                    #if DEBUG
                    static func name(of number: Int) -> String {
                        switch number {
                        case 0: "zero"
                        default: "other"
                        }
                    }
                    #endif
                }
                """,
            message: "give the enum a case, because sample() returns one of its cases",
            line: 1,
            column: 1
        ),
        SampleExpansionTests.Refused(
            name: "an enum whose only case is marked @available",
            source: """
                @Sample
                enum Mode {
                    @available(*, unavailable)
                    case removed
                }
                """,
            message: noCaseToReturn,
            line: 1,
            column: 1
        ),
    ]

    /// An enum gets a `sample()`, and no `samples(_:)`: its cases are already its list, which
    /// `CaseIterable` gives.
    @Test("Sample accepts every enum it can write, with a sample and no samples", arguments: acceptedEnums)
    func acceptsEveryEnumItCanWrite(_ sample: SampleExpansionTests.Accepted) throws {
        let (expanded, diagnostics) = SampleExpansion.expand(sample.source)

        #expect(diagnostics.isEmpty)
        #expect(!expanded.hasError)
        #expect(SampleExpansion.writtenFunction(named: "sample", in: expanded) != nil)
        #expect(SampleExpansion.writtenFunction(named: "samples", in: expanded) == nil)
    }

    /// A release build of an app target that declares the enum must carry no `sample()`, and a
    /// test that imports the module without `@testable` can call a public or package enum's.
    @Test("An enum's sample is written for debug builds only, as visible as the enum", arguments: enumVisibilities)
    func enumSampleIsWrittenForDebugBuildsOnlyAsVisibleAsTheEnum(declaration: String, access: String?) throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            @Sample
            \(declaration) Shipping {
                case standard
            }
            """
        )

        let function = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        let clause = sequence(first: Syntax(function), next: \.parent)
            .lazy
            .compactMap { element in element.as(IfConfigClauseSyntax.self) }
            .first
        #expect(clause?.condition?.trimmedDescription == "DEBUG")
        #expect(SampleExpansion.accessLevel(of: function) == access)
    }

    @Test("Sample refuses an enum it can't write a sample for, at the attribute", arguments: refused)
    func refusesAnEnumItCannotWrite(_ sample: SampleExpansionTests.Refused) {
        let (_, diagnostics) = SampleExpansion.expand(sample.source)

        let expected = ["\(sample.line):\(sample.column): understudy.error: @Sample: \(sample.message)"]
        #expect(diagnostics == expected)
    }
}

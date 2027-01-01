//
//  SampleExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// What a person writing `@Sample` sees from the macro: every struct it can write a sample for is
/// accepted, the sample is in debug builds only and as visible as the struct, and everything it
/// can't write is refused where the problem is, with what to do instead. What the samples hold is
/// tested where the compiler builds them, in `SampleTests`.
@Suite("@Sample accepts what it can write and explains what it can't")
struct SampleExpansionTests {
    /// A struct or an enum the macro must accept.
    struct Accepted: CustomTestStringConvertible, Sendable {
        let name: String
        let source: String

        var testDescription: String {
            name
        }
    }

    /// A declaration the macro must refuse, with the message and where it points.
    struct Refused: CustomTestStringConvertible, Sendable {
        let name: String
        let source: String
        let message: String
        let line: Int
        let column: Int

        var testDescription: String {
            name
        }
    }

    /// Each way a struct is declared, and the access level its sample must have.
    static let visibilities: [(declaration: String, access: String?)] = [
        ("public struct", "public"),
        ("package struct", "package"),
        ("struct", nil),
        ("private struct", nil),
    ]

    /// What the macro says at a `@SampleDefault` mark inside `#if`, in a type whose sample calls
    /// an `init`.
    static let markInsideCondition =
        "move @SampleDefault out of #if; sample(...) is written once for every build, so it can't "
        + "follow a clause that may not be the active one"

    static let accepted: [Accepted] = [
        Accepted(
            name: "a property of every type with a fixed default",
            source: """
                @Sample
                struct Defaults {
                    let text: String
                    let slice: Substring
                    let flag: Bool
                    let int: Int
                    let int8: Int8
                    let int16: Int16
                    let int32: Int32
                    let int64: Int64
                    let uint: UInt
                    let uint8: UInt8
                    let uint16: UInt16
                    let uint32: UInt32
                    let uint64: UInt64
                    let double: Double
                    let float: Float
                    let cgFloat: CGFloat
                    let decimal: Decimal
                    let date: Date
                    let id: UUID
                    let link: URL
                    let note: String?
                    let forced: String!
                    let spelled: Optional<String>
                    let list: [String]
                    let table: [String: Int]
                    let set: Set<Int>
                    let array: Array<Int>
                    let dictionary: Dictionary<String, Int>
                    let seller: Seller
                }
                """
        ),
        Accepted(
            name: "properties the memberwise initializer leaves out or fills",
            source: """
                @Sample
                struct Counter {
                    static let limit = 10
                    lazy var cache: [Int] = []
                    let kind = "counter"
                    var stock: Int = 5
                    @SampleDefault("EGP") let currency: String
                    @UnderstudySamples.SampleDefault(4.5) var rating: Double
                    var value: Int {
                        didSet {
                            print(value)
                        }
                    }
                    var doubled: Int {
                        value * 2
                    }
                    var tripled: Int {
                        get {
                            value * 3
                        }
                    }
                    func reset() { }
                }
                """
        ),
        Accepted(
            name: "a struct with no stored properties",
            source: """
                @Sample
                struct Empty { }
                """
        ),
    ]

    static let refused: [Refused] = [
        Refused(
            name: "a stored property with no type",
            source: """
                @Sample
                struct Product {
                    var stock = 5
                }
                """,
            message: "give 'stock' a type, because its sample(...) parameter needs one",
            line: 3,
            column: 9
        ),
        Refused(
            name: "a tuple of stored properties",
            source: """
                @Sample
                struct Point {
                    let (x, y): (Int, Int)
                }
                """,
            message: "declare each property on its own, such as 'let x: Int', so each gets its own "
                + "sample(...) parameter",
            line: 3,
            column: 9
        ),
    ]

    @Test("Sample accepts every struct it can write", arguments: accepted)
    func acceptsEveryStructItCanWrite(_ sample: Accepted) {
        let (expanded, diagnostics) = SampleExpansion.expand(sample.source)

        #expect(diagnostics.isEmpty)
        #expect(!expanded.hasError)
        #expect(SampleExpansion.writtenFunction(named: "sample", in: expanded) != nil)
        #expect(SampleExpansion.writtenFunction(named: "samples", in: expanded) != nil)
    }

    /// A release build must carry no `sample(...)` or `samples(_:)`, and an app target must still
    /// build in release.
    @Test("The sample and the samples are written for debug builds only", arguments: ["sample", "samples"])
    func sampleIsWrittenForDebugBuildsOnly(functionName: String) throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            @Sample
            struct Seller {
                let name: String
            }
            """
        )

        let function = try #require(SampleExpansion.writtenFunction(named: functionName, in: expanded))
        let clause = SampleExpansion.enclosingCondition(of: function)
        #expect(clause?.condition?.trimmedDescription == "DEBUG")
        #expect(clause?.poundKeyword.tokenKind == .poundIf)
    }

    /// A test that imports the module without `@testable` can call the sample and the samples of
    /// a public or package struct, and an internal struct's stay internal.
    @Test("The sample and the samples are as visible as their struct", arguments: visibilities)
    func sampleIsAsVisibleAsItsStruct(declaration: String, access: String?) throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            @Sample
            \(declaration) Seller {
                let name: String
            }
            """
        )

        let sample = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        let samples = try #require(SampleExpansion.writtenFunction(named: "samples", in: expanded))
        #expect(SampleExpansion.accessLevel(of: sample) == access)
        #expect(SampleExpansion.accessLevel(of: samples) == access)
    }

    /// Only `@SampleDefault` picks a property's sample value; another attribute's argument, such
    /// as a property wrapper's, is not one.
    @Test("Only @SampleDefault picks a sample value, not another attribute's argument")
    func onlySampleDefaultPicksTheValue() throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            @Sample
            struct Seller {
                @Clamped(9) var rating: Int
            }
            """
        )

        let function = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        #expect(function.signature.trimmedDescription.contains("rating: Int = 0"))
    }

    /// A type named inside `Swift` or `Foundation` is read as the standard type, so it gets that
    /// type's default. One named inside another module or type is not a standard type the macro
    /// knows, so it gets its own `.sample()`, which a running test can't show without declaring
    /// such a type in another module.
    @Test("A type named inside Swift is the standard type, and one inside another gets its own sample")
    func typeNamedInsideAModuleIsReadByThatModule() throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            @Sample
            struct Seller {
                let rank: Swift.Int
                let tier: Catalog.Int
            }
            """
        )

        let function = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        let signature = function.signature.trimmedDescription
        #expect(signature.contains("rank: Swift.Int = 0"))
        #expect(signature.contains("tier: Catalog.Int = .sample()"))
    }

    /// The macro reads a type by its name, as `sample(...)` always has, so the docs tell the author
    /// of a type named like a standard one, such as `UUID`, to give it a `@SampleDefault`. Then the
    /// sample uses that value and the samples pass none, so the code builds whatever the type is.
    @Test("A SampleDefault keeps a type named like a standard one out of the numbered values")
    func sampleDefaultKeepsATypeNamedLikeAStandardOneOutOfTheNumbering() throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            struct UUID {}

            @Sample
            struct Seller {
                @SampleDefault(UUID()) let id: UUID
                let name: String
            }
            """
        )

        let sample = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        let samples = try #require(SampleExpansion.writtenFunction(named: "samples", in: expanded))
        let body = samples.body?.trimmedDescription ?? ""
        #expect(sample.signature.trimmedDescription.contains("id: UUID = UUID()"))
        #expect(!body.contains("id:"))
        #expect(body.contains("name:"))
    }

    @Test("A default of several lines keeps its shape, whatever line endings its file has", arguments: ["\r\n", "\r"])
    func multilineDefaultMovesAsOne(lineBreak: String) throws {
        let source = #"""
            @Sample
            struct Recipe {
                var note: String = """
                    Rest.
                    """
                let title: String
            }
            """#

        let (expanded, _) = SampleExpansion.expand(source)
        let (converted, _) = SampleExpansion.expand(source.replacing("\n", with: lineBreak))

        let sample = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        let fromConverted = try #require(SampleExpansion.writtenFunction(named: "sample", in: converted))
        let lines = sample.description.split(whereSeparator: \.isNewline)
        #expect(sample.description.contains("Rest."))
        #expect(fromConverted.description.split(whereSeparator: \.isNewline) == lines)
    }

    @Test("Sample refuses what it can't write, where the problem is", arguments: refused)
    func refusesWhatItCannotWriteWhereTheProblemIs(_ sample: Refused) {
        let (_, diagnostics) = SampleExpansion.expand(sample.source)

        let expected = ["\(sample.line):\(sample.column): understudy.error: @Sample: \(sample.message)"]
        #expect(diagnostics == expected)
    }
}

//
//  SampleExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftDiagnostics
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import Testing
import UnderstudySamplesMacros

/// What a person writing `@Sample` sees from the macro: every struct it can write a sample for is
/// accepted, the sample is in debug builds only and as visible as the struct, and everything it
/// can't write is refused where the problem is, with what to do instead. What the samples hold is
/// tested where the compiler builds them, in `SampleTests`.
@Suite("@Sample accepts what it can write and explains what it can't")
struct SampleExpansionTests {
    /// A struct the macro must accept.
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

    /// The identifier of every error Understudy reports, so tools can tell its errors apart.
    private static let understudyError = MessageID(domain: "Understudy", id: "error")

    private static let macros: [String: MacroSpec] = [
        "Sample": MacroSpec(type: SampleMacro.self),
        "SampleDefault": MacroSpec(type: SampleDefaultMacro.self),
    ]

    /// Each way a struct is declared, and the access level its sample must have.
    static let visibilities: [(declaration: String, access: String?)] = [
        ("public struct", "public"),
        ("package struct", "package"),
        ("struct", nil),
        ("private struct", nil),
    ]

    /// Each way an enum is declared, and the access level its sample must have.
    static let enumVisibilities: [(declaration: String, access: String?)] = [
        ("public enum", "public"),
        ("package enum", "package"),
        ("enum", nil),
        ("private enum", nil),
    ]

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

    /// What the macro says when it is attached to anything but a struct or an enum.
    private static let structOrEnumOnly =
        "attach it to a struct or an enum; sample() builds a struct with its memberwise initializer "
        + "and an enum with one of its cases"

    /// Each shape of enum case the macro reads: plain cases, several on one line, labelled,
    /// unlabelled and defaulted values, and cases that hold the enum, which it skips.
    static let acceptedEnums: [Accepted] = [
        Accepted(
            name: "plain cases, several on one line",
            source: """
                @Sample
                enum Shipping {
                    case standard, express
                    case pickup
                }
                """
        ),
        Accepted(
            name: "labelled, unlabelled and defaulted values",
            source: """
                @Sample
                enum Payment {
                    case card(_ number: String, expiry: Date, Decimal, attempts: Int = 3, seller: Seller)
                }
                """
        ),
        Accepted(
            name: "cases that hold the enum before one that doesn't",
            source: """
                @Sample
                indirect enum `Node` {
                    indirect case wrapped(Int)
                    case child(Node)
                    case boxed(Box<Self>)
                    case pair(first: Node = .empty, Catalog.Node, parent: Node?, children: [Node])
                    case empty
                }
                """
        ),
    ]

    static let refused: [Refused] = [
        Refused(
            name: "a class",
            source: """
                @Sample
                final class Seller {
                    let name: String
                }
                """,
            message: structOrEnumOnly,
            line: 1,
            column: 1
        ),
        Refused(
            name: "an actor",
            source: """
                @Sample
                actor Inventory {
                    let count: Int
                }
                """,
            message: structOrEnumOnly,
            line: 1,
            column: 1
        ),
        Refused(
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
        Refused(
            name: "an enum whose every case holds the enum",
            source: """
                @Sample
                indirect enum Tree {
                    indirect case leaf(Leaf)
                    case node(Tree, Self)
                }
                """,
            message: "give the enum a case that doesn't hold the enum itself, such as one with no values; "
                + "every case does, so sample() would never finish building one",
            line: 1,
            column: 1
        ),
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
        let (expanded, diagnostics) = expand(sample.source)

        #expect(diagnostics.isEmpty)
        #expect(!expanded.hasError)
        #expect(writtenFunction(named: "sample", in: expanded) != nil)
        #expect(writtenFunction(named: "samples", in: expanded) != nil)
    }

    /// An enum gets a `sample()` with no parameters, and no `samples(_:)`: its cases are already
    /// its list, which `CaseIterable` gives.
    @Test("Sample accepts every enum it can write, with a sample and no samples", arguments: acceptedEnums)
    func acceptsEveryEnumItCanWrite(_ sample: Accepted) throws {
        let (expanded, diagnostics) = expand(sample.source)

        #expect(diagnostics.isEmpty)
        #expect(!expanded.hasError)
        let function = try #require(writtenFunction(named: "sample", in: expanded))
        #expect(function.signature.parameterClause.parameters.isEmpty)
        #expect(writtenFunction(named: "samples", in: expanded) == nil)
    }

    /// A release build of an app target that declares the enum must carry no `sample()`, and a
    /// test that imports the module without `@testable` can call a public or package enum's.
    @Test("An enum's sample is written for debug builds only, as visible as the enum", arguments: enumVisibilities)
    func enumSampleIsWrittenForDebugBuildsOnlyAsVisibleAsTheEnum(declaration: String, access: String?) throws {
        let (expanded, _) = expand(
            """
            @Sample
            \(declaration) Shipping {
                case standard
            }
            """
        )

        let function = try #require(writtenFunction(named: "sample", in: expanded))
        let clause = sequence(first: Syntax(function), next: \.parent)
            .lazy
            .compactMap { element in element.as(IfConfigClauseSyntax.self) }
            .first
        #expect(clause?.condition?.trimmedDescription == "DEBUG")
        #expect(accessLevel(of: function) == access)
    }

    /// A release build must carry no `sample(...)` or `samples(_:)`, and an app target must still
    /// build in release.
    @Test("The sample and the samples are written for debug builds only", arguments: ["sample", "samples"])
    func sampleIsWrittenForDebugBuildsOnly(functionName: String) throws {
        let (expanded, _) = expand(
            """
            @Sample
            struct Seller {
                let name: String
            }
            """
        )

        let function = try #require(writtenFunction(named: functionName, in: expanded))
        let clause = sequence(first: Syntax(function), next: \.parent)
            .lazy
            .compactMap { element in element.as(IfConfigClauseSyntax.self) }
            .first
        #expect(clause?.condition?.trimmedDescription == "DEBUG")
        #expect(clause?.poundKeyword.tokenKind == .poundIf)
    }

    /// A test that imports the module without `@testable` can call the sample and the samples of
    /// a public or package struct, and an internal struct's stay internal.
    @Test("The sample and the samples are as visible as their struct", arguments: visibilities)
    func sampleIsAsVisibleAsItsStruct(declaration: String, access: String?) throws {
        let (expanded, _) = expand(
            """
            @Sample
            \(declaration) Seller {
                let name: String
            }
            """
        )

        let sample = try #require(writtenFunction(named: "sample", in: expanded))
        let samples = try #require(writtenFunction(named: "samples", in: expanded))
        #expect(accessLevel(of: sample) == access)
        #expect(accessLevel(of: samples) == access)
    }

    /// Only `@SampleDefault` picks a property's sample value; another attribute's argument, such
    /// as a property wrapper's, is not one.
    @Test("Only @SampleDefault picks a sample value, not another attribute's argument")
    func onlySampleDefaultPicksTheValue() throws {
        let (expanded, _) = expand(
            """
            @Sample
            struct Seller {
                @Clamped(9) var rating: Int
            }
            """
        )

        let function = try #require(writtenFunction(named: "sample", in: expanded))
        #expect(function.signature.trimmedDescription.contains("rating: Int = 0"))
    }

    /// A type named inside `Swift` or `Foundation` is read as the standard type, so it gets that
    /// type's default. One named inside another module or type is not a standard type the macro
    /// knows, so it gets its own `.sample()`, which a running test can't show without declaring
    /// such a type in another module.
    @Test("A type named inside Swift is the standard type, and one inside another gets its own sample")
    func typeNamedInsideAModuleIsReadByThatModule() throws {
        let (expanded, _) = expand(
            """
            @Sample
            struct Seller {
                let rank: Swift.Int
                let tier: Catalog.Int
            }
            """
        )

        let function = try #require(writtenFunction(named: "sample", in: expanded))
        let signature = function.signature.trimmedDescription
        #expect(signature.contains("rank: Swift.Int = 0"))
        #expect(signature.contains("tier: Catalog.Int = .sample()"))
    }

    /// The macro reads a type by its name, as `sample(...)` always has, so the docs tell the author
    /// of a type named like a standard one, such as `UUID`, to give it a `@SampleDefault`. Then the
    /// sample uses that value and the samples pass none, so the code builds whatever the type is.
    @Test("A SampleDefault keeps a type named like a standard one out of the numbered values")
    func sampleDefaultKeepsATypeNamedLikeAStandardOneOutOfTheNumbering() throws {
        let (expanded, _) = expand(
            """
            struct UUID {}

            @Sample
            struct Seller {
                @SampleDefault(UUID()) let id: UUID
                let name: String
            }
            """
        )

        let sample = try #require(writtenFunction(named: "sample", in: expanded))
        let samples = try #require(writtenFunction(named: "samples", in: expanded))
        let body = samples.body?.trimmedDescription ?? ""
        #expect(sample.signature.trimmedDescription.contains("id: UUID = UUID()"))
        #expect(!body.contains("id:"))
        #expect(body.contains("name:"))
    }

    @Test("Sample refuses what it can't write, where the problem is", arguments: refused)
    func refusesWhatItCannotWriteWhereTheProblemIs(_ sample: Refused) {
        let (_, diagnostics) = expand(sample.source)

        let expected = ["\(sample.line):\(sample.column): understudy.error: @Sample: \(sample.message)"]
        #expect(diagnostics == expected)
    }

    /// The function the macro wrote with this name in an expanded file, if it wrote one.
    private func writtenFunction(named name: String, in file: Syntax) -> FunctionDeclSyntax? {
        file.tokens(viewMode: .sourceAccurate)
            .first { token in
                token.tokenKind == .identifier(name) && token.parent?.is(FunctionDeclSyntax.self) == true
            }?
            .parent?.as(FunctionDeclSyntax.self)
    }

    /// The access level a function is written with, or `nil` for the default.
    private func accessLevel(of function: FunctionDeclSyntax) -> String? {
        let levels = ["public", "package", "internal", "fileprivate", "private"]
        return function.modifiers.first { modifier in levels.contains(modifier.name.text) }?.name.text
    }

    /// Expands the macros in `source`, and gives the expanded file and each diagnostic as
    /// "line:column: source: message", where the source is "understudy.error" for an error with
    /// Understudy's identifier.
    private func expand(_ source: String) -> (Syntax, [String]) {
        let file = Parser.parse(source: source)
        let context = BasicMacroExpansionContext(
            sourceFiles: [file: .init(moduleName: "TestModule", fullFilePath: "test.swift")]
        )
        let expanded = file.expand(
            macroSpecs: Self.macros,
            contextGenerator: { syntax in
                BasicMacroExpansionContext(sharingWith: context, lexicalContext: syntax.allMacroLexicalContexts())
            },
            indentationWidth: .spaces(4)
        )
        let diagnostics = context.diagnostics.map { diagnostic in
            let location = context.location(
                for: diagnostic.position,
                anchoredAt: diagnostic.node,
                fileName: "test.swift"
            )
            let isError = diagnostic.diagnosticID == Self.understudyError && diagnostic.diagMessage.severity == .error
            let source = isError ? "understudy.error" : "other"
            return "\(location.line):\(location.column): \(source): \(diagnostic.message)"
        }
        return (expanded, diagnostics)
    }
}

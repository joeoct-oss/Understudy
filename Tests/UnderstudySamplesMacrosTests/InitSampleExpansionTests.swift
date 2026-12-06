//
//  InitSampleExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// What a person writing `@Sample` on a struct that declares its own `init` sees from the macro:
/// the `init` it can call is accepted, and an `init` it can't choose or call is refused where the
/// problem is, with what to do instead. What the samples hold is tested where the compiler builds
/// them, in `InitSampleTests`.
@Suite("@Sample on a struct with its own init accepts what it can call and explains what it can't")
struct InitSampleExpansionTests {
    /// Each kind of `init` the macro can choose and call: the only one, one with a parameter of
    /// each kind of name, specifier and default, one marked among several, one beside another
    /// inside `#if`, marks written with the module's name or in backticks, an `init` on the main
    /// actor, and a struct with a `@SampleDefault` on a property with no written type, on a lazy
    /// property, or on one no `init` sets. What each
    /// sample holds is checked where the compiler builds the same shapes, in `InitSampleTests`.
    static let accepted: [SampleExpansionTests.Accepted] = [
        SampleExpansionTests.Accepted(
            name: "the only init",
            source: """
                @Sample
                struct Account {
                    let id: UUID
                    init(id: UUID) {
                        self.id = id
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "an init with no label, another name, its own default and a SampleDefault",
            source: """
                @Sample
                struct Label {
                    let text: String
                    let owner: String
                    let size: Int
                    @SampleDefault("EGP") let currency: String
                    init(_ text: String, for owner: String, size: Int = 12, currency: String) {
                        self.text = text
                        self.owner = owner
                        self.size = size
                        self.currency = currency
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "the init marked among several",
            source: """
                @Sample
                struct Temperature {
                    let kelvin: Double
                    init(celsius: Double) {
                        kelvin = celsius + 273.15
                    }
                    @SampleInit
                    init(kelvin: Double) {
                        self.kelvin = kelvin
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "the init outside #if, beside one inside it",
            source: """
                @Sample
                struct Account {
                    let id: UUID
                    init(id: UUID) {
                        self.id = id
                    }
                    #if DEBUG
                    init(debugID: UUID) {
                        id = debugID
                    }
                    #endif
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "an init marked with the module's name",
            source: """
                @Sample
                struct Temperature {
                    let kelvin: Double
                    init(celsius: Double) {
                        kelvin = celsius + 273.15
                    }
                    @UnderstudySamples.SampleInit
                    init(kelvin: Double) {
                        self.kelvin = kelvin
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a SampleDefault on a property with no written type",
            source: """
                @Sample
                struct Shelf {
                    @SampleDefault(3) var rows = 1
                    let (width, depth): (Int, Int)
                    init(rows: Int) {
                        self.rows = rows
                        (width, depth) = (1, 1)
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "parameters the init ignores or takes with a specifier",
            source: """
                @Sample
                struct Seat {
                    let number: Int
                    let row: String
                    init(rating _: Int, number: consuming Int, row: borrowing String) {
                        self.number = number
                        self.row = copy row
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "marks written in backticks",
            source: """
                @Sample
                struct Fee {
                    @`SampleDefault`("EGP") let currency: String
                    init(amount _: Decimal) {
                        currency = "USD"
                    }
                    @`SampleInit`
                    init(currency: String) {
                        self.currency = currency
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "SampleDefault marks on properties no init sets",
            source: """
                @Sample
                struct Rack {
                    @SampleDefault(9) static let limit = 1
                    @SampleDefault("floor") let kind = "wall"
                    @SampleDefault([1]) lazy var cache: [Int] = []
                    @SampleDefault(2) var doubled: Int {
                        rows * 2
                    }
                    let rows: Int
                    init(rows: Int) {
                        self.rows = rows
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a SampleDefault on a lazy property an init sets",
            source: """
                @Sample
                struct Turnstile {
                    @SampleDefault(9) lazy var count: Int = 1
                    init(count: Int) {
                        self.count = count
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a SampleDefault named like one parameter's label and another's inner name",
            source: """
                @Sample
                struct Tally {
                    @SampleDefault(7) let count: Int
                    let total: Int
                    init(count total: Int, amount count: Int) {
                        self.total = total
                        self.count = count
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "an init on the main actor, written with its module's name",
            source: """
                @Sample
                struct Notice {
                    let text: String
                    @_Concurrency.MainActor
                    init(text: String) {
                        self.text = text
                    }
                }
                """
        ),
    ]

    static let refused: [SampleExpansionTests.Refused] = [
        SampleExpansionTests.Refused(
            name: "two inits with none marked",
            source: """
                @Sample
                struct Temperature {
                    let kelvin: Double
                    init(celsius: Double) {
                        kelvin = celsius + 273.15
                    }
                    init(kelvin: Double) {
                        self.kelvin = kelvin
                    }
                }
                """,
            message: "mark the init sample(...) calls with @SampleInit, because 'Temperature' "
                + "declares 2 of them",
            line: 2,
            column: 8
        ),
        SampleExpansionTests.Refused(
            name: "two marked inits",
            source: """
                @Sample
                struct Temperature {
                    let kelvin: Double
                    @SampleInit init(celsius: Double) {
                        kelvin = celsius + 273.15
                    }
                    @SampleInit init(kelvin: Double) {
                        self.kelvin = kelvin
                    }
                }
                """,
            message: "mark only one init with @SampleInit, because sample(...) calls one; remove "
                + "this mark or the first one",
            line: 7,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a marked init inside #if",
            source: """
                @Sample
                struct Account {
                    let id: UUID
                    init(id: UUID) {
                        self.id = id
                    }
                    #if DEBUG
                    @SampleInit init(debugID: UUID) {
                        id = debugID
                    }
                    #endif
                }
                """,
            message: "move the init marked @SampleInit out of #if, because it may not exist where "
                + "sample(...) is built",
            line: 8,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "inits only inside #if",
            source: """
                @Sample
                struct Account {
                    let id: UUID
                    #if DEBUG
                    init(debugID: UUID) {
                        id = debugID
                    }
                    #endif
                }
                """,
            message: "declare an init outside #if for sample(...) to call, because one inside #if "
                + "may not exist where sample(...) is built",
            line: 2,
            column: 8
        ),
        SampleExpansionTests.Refused(
            name: "a SampleDefault on a var with a value, which no parameter is named like",
            source: """
                @Sample
                struct Price {
                    @SampleDefault("EGP") var currency = "USD"
                    init() { }
                }
                """,
            message: "'currency' isn't set by the init sample(...) calls, so this default has "
                + "nowhere to go; give that init a 'currency' parameter of the same type, or remove the mark",
            line: 3,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a SampleDefault on a property whose parameter has another type",
            source: """
                @Sample
                struct Price {
                    @SampleDefault("EGP") let currency: String
                    init(currency: Substring) {
                        self.currency = String(currency)
                    }
                }
                """,
            message: "'currency' isn't set by the init sample(...) calls, so this default has "
                + "nowhere to go; give that init a 'currency' parameter of the same type, or remove the mark",
            line: 3,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a SampleDefault inside #if",
            source: """
                @Sample
                struct Badge {
                    #if os(Linux)
                    @SampleDefault(7) let level: Int
                    #endif
                    init(level: Int) {
                        self.level = level
                    }
                }
                """,
            message: SampleExpansionTests.markInsideCondition,
            line: 4,
            column: 5
        ),
    ]

    /// Each `init` that `sample(...)` can't call, as written in a struct, and why.
    static let uncallable: [(initializer: String, reason: String)] = [
        ("init?(id: UUID)", "a failable init"),
        ("init!(id: UUID)", "a failable init"),
        ("init(id: UUID) throws", "a throwing init"),
        ("init(id: UUID) async", "an async init"),
        ("init<Identifier>(id: Identifier)", "a generic init"),
        ("init(id: some Hashable)", "a generic init"),
        ("init(id: UUID) where Self: Sendable", "a generic init"),
    ]

    /// What the macro says at an `init` it can't call, for each reason.
    private static func cannotCall(_ reason: String) -> String {
        "@Sample: sample(...) can't call \(reason), because it builds its value in one plain call; mark "
            + "another init with @SampleInit, or add one that isn't"
    }

    @Test(
        "Sample writes its sample and samples inside #if DEBUG for every init it can call, without a diagnostic",
        arguments: accepted
    )
    func acceptsEveryInitItCanCall(_ sample: SampleExpansionTests.Accepted) throws {
        let (expanded, diagnostics) = SampleExpansion.expand(sample.source)

        let sampleFunction = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        let samplesFunction = try #require(SampleExpansion.writtenFunction(named: "samples", in: expanded))
        #expect(diagnostics.isEmpty)
        #expect(!expanded.hasError)
        #expect(SampleExpansion.enclosingCondition(of: sampleFunction)?.condition?.trimmedDescription == "DEBUG")
        #expect(SampleExpansion.enclosingCondition(of: samplesFunction)?.condition?.trimmedDescription == "DEBUG")
    }

    /// The test harness refuses any peer macro on a declaration of several properties, which the
    /// compiler accepts, so only what `@Sample` itself says is checked here. What the sample holds
    /// is checked in `InitSampleTests`.
    @Test("Sample reads a SampleDefault on a declaration of two properties without a diagnostic of its own")
    func readsAMarkOnADeclarationOfTwoProperties() throws {
        let (expanded, diagnostics) = SampleExpansion.expand(
            """
            @Sample
            struct Grid {
                @SampleDefault(4) var columns, rows: Int
                init(columns: Int, rows: Int) {
                    self.columns = columns
                    self.rows = rows
                }
            }
            """
        )

        let ownDiagnostics = diagnostics.filter { diagnostic in diagnostic.contains("understudy.") }
        let sampleFunction = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        #expect(ownDiagnostics.isEmpty)
        #expect(SampleExpansion.enclosingCondition(of: sampleFunction)?.condition?.trimmedDescription == "DEBUG")
    }

    /// An `init` only some systems have can only be called from a sample those systems have too.
    @Test("The sample and the samples carry the availability of the init they call", arguments: ["sample", "samples"])
    func sampleCarriesTheAvailabilityOfItsInit(functionName: String) throws {
        let (expanded, diagnostics) = SampleExpansion.expand(
            """
            @Sample
            struct Account {
                let id: UUID
                @available(macOS 13, *)
                init(id: UUID) {
                    self.id = id
                }
            }
            """
        )

        let function = try #require(SampleExpansion.writtenFunction(named: functionName, in: expanded))
        let attributes = function.attributes.map { attribute in attribute.trimmedDescription }
        let expected = ["@available(macOS 13, *)"]
        #expect(diagnostics.isEmpty)
        #expect(attributes == expected)
    }

    @Test("Sample refuses an init it can't choose or use, where the problem is", arguments: refused)
    func refusesAnInitItCannotUse(_ sample: SampleExpansionTests.Refused) {
        let (_, diagnostics) = SampleExpansion.expand(sample.source)

        let expected = ["\(sample.line):\(sample.column): understudy.error: @Sample: \(sample.message)"]
        #expect(diagnostics == expected)
    }

    @Test("Sample refuses an init it can't call, at the init, with the reason", arguments: uncallable)
    func refusesAnInitItCannotCall(initializer: String, reason: String) {
        let (_, diagnostics) = SampleExpansion.expand(
            """
            @Sample
            struct Account {
                let id: UUID
                \(initializer) {
                    fatalError()
                }
            }
            """
        )

        let expected = ["4:5: understudy.error: \(Self.cannotCall(reason))"]
        #expect(diagnostics == expected)
    }
}

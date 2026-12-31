//
//  InitParameterExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// What a person writing `@Sample` on a struct with its own `init` sees about that `init`'s
/// parameters: each keeps its label and gets a name, and a parameter `sample(...)` can't pass on
/// is refused at the parameter. What the samples hold is tested where the compiler builds them, in
/// `InitSampleTests`.
@Suite("@Sample passes on an init's parameters and explains one it can't")
struct InitParameterExpansionTests {
    /// What the macro says at an `inout`, variadic or `@autoclosure` parameter.
    private static let cannotPass =
        "sample(...) can't pass an inout, variadic or @autoclosure parameter such as this one; mark "
        + "another init with @SampleInit, or add one without it"

    /// What the macro says at a parameter with neither a label nor a name.
    private static let needsAName =
        "give this parameter a name, such as 'value', because sample(...) passes each value by name; "
        + "or mark another init with @SampleInit"

    /// Each `init` parameter `sample(...)` can't pass on, and why.
    static let unpassable: [(parameter: String, message: String)] = [
        ("ids: inout [UUID]", cannotPass),
        ("ids: UUID...", cannotPass),
        ("ids: @autoclosure () -> [UUID]", cannotPass),
        ("_ _: [UUID]", needsAName),
        ("_: [UUID]", needsAName),
    ]

    @Test("Sample refuses a parameter it can't pass on, at the parameter", arguments: unpassable)
    func refusesAParameterItCannotPass(parameter: String, message: String) {
        let (_, diagnostics) = SampleExpansion.expand(
            """
            @Sample
            struct Account {
                let ids: [UUID]
                init(\(parameter)) {
                    fatalError()
                }
            }
            """
        )

        let expected = ["4:10: understudy.error: @Sample: \(message)"]
        #expect(diagnostics == expected)
    }

    @Test("Sample names a parameter the init ignores after its label, and calls the init by each label")
    func namesEachParameterAndLabel() {
        let (expanded, diagnostics) = SampleExpansion.expand(
            """
            @Sample
            struct Seat {
                @SampleDefault(4) let level: Int
                let name: String
                init(
                    first name: String, level _: Int, `item count` _: Int, `row_1` _: Int, `default`: Int,
                    `inout`: Int, `2nd`: Int
                ) {
                    self.name = name
                    level = 1
                }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        let sample = expanded.description
        let parameters = """
                    first name: String = "",
                    level ignoredLevel: Int = 4,
                    `item count` ignoredItemCount: Int = 0,
                    `row_1` ignoredRow_1: Int = 0,
                    `default`: Int = 0,
                    `inout`: Int = 0,
                    `2nd`: Int = 0
            """
        #expect(sample.contains(parameters))
        // A call takes any keyword but `inout` as a label with no backticks, and no name that isn't
        // a plain word.
        let call =
            "Self(first: name, level: ignoredLevel, `item count`: ignoredItemCount, row_1: ignoredRow_1, "
            + "default: `default`, `inout`: `inout`, `2nd`: `2nd`)"
        #expect(sample.contains(call))
    }
}

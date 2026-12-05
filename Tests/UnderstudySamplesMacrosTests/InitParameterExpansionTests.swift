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
/// parameters: a parameter `sample(...)` can't pass on is refused at the parameter. What the
/// samples hold is tested where the compiler builds them, in `InitSampleTests`.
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
}

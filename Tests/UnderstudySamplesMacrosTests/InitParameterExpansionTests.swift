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
/// parameters and attributes: a parameter `sample(...)` can't pass on is refused at the
/// parameter, a lazy property's mark reaches the parameter that matches it, and an `init` on the
/// main actor puts its sample there too. What the samples hold is tested where the compiler builds
/// them, in `InitSampleTests`.
@Suite("@Sample passes on an init's parameters and explains one it can't")
struct InitParameterExpansionTests {
    /// What the macro says at an `inout` or variadic parameter.
    private static let cannotPass =
        "sample(...) can't pass an inout or variadic parameter such as this one; mark another init "
        + "with @SampleInit, or add one without it"

    /// What the macro says at a parameter with neither a label nor a name.
    private static let needsAName =
        "give this parameter a name, such as 'value', because sample(...) passes each value by name; "
        + "or mark another init with @SampleInit"

    /// Each `init` parameter `sample(...)` can't pass on, and why.
    static let unpassable: [(parameter: String, message: String)] = [
        ("ids: inout [UUID]", cannotPass),
        ("ids: UUID...", cannotPass),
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

    /// A struct with a lazy property reads it only through `mutating` access, so a running test of
    /// this shape needs more than the sample; the expansion shows the default the mark sets.
    @Test("A lazy property's SampleDefault sets the init parameter that matches it")
    func lazyPropertysMarkSetsTheMatchingParameter() throws {
        let (expanded, diagnostics) = SampleExpansion.expand(
            """
            @Sample
            struct Counter {
                @SampleDefault(9) lazy var count: Int = 1
                init(count: Int) {
                    self.count = count
                }
            }
            """
        )

        let sample = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        #expect(diagnostics.isEmpty)
        #expect(sample.signature.trimmedDescription.contains("count: Int = 9"))
    }

    @Test("An init on the main actor puts its sample and samples there", arguments: ["sample", "samples"])
    func mainActorInitPutsItsSampleThere(functionName: String) throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            @Sample
            struct Greeting {
                let text: String
                @MainActor
                init(text: String) {
                    self.text = text
                }
            }
            """
        )

        let function = try #require(SampleExpansion.writtenFunction(named: functionName, in: expanded))
        let attributes = function.attributes.map { attribute in attribute.trimmedDescription }
        let expected = ["@MainActor"]
        #expect(attributes == expected)
    }
}

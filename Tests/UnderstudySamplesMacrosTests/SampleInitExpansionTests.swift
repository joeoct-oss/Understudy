//
//  SampleInitExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing

/// What a person writing `@SampleInit` sees from the macros: a mark that `@Sample` would ignore is
/// refused at the mark, with what to do instead. Which `init` the sample calls is tested in
/// `InitSampleExpansionTests` and `InitSampleTests`.
@Suite("@SampleInit explains a mark that would be ignored")
struct SampleInitExpansionTests {
    static let refusedMarks: [SampleExpansionTests.Refused] = [
        SampleExpansionTests.Refused(
            name: "a mark on a function",
            source: """
                @Sample
                struct Account {
                    let id: UUID
                    @SampleInit func reset() { }
                }
                """,
            message: "attach it to an init, the one the type's sample(...) calls",
            line: 4,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a mark on an init in an extension",
            source: """
                extension Account {
                    @SampleInit init(email: String) {
                        self.init(id: UUID(), email: email)
                    }
                }
                """,
            message: "move the init into the type's body, because @Sample reads only the body",
            line: 2,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a mark on an init of an enum",
            source: """
                @Sample
                enum Theme {
                    case light
                    case dark
                    @SampleInit init(isDark: Bool) {
                        self = isDark ? .dark : .light
                    }
                }
                """,
            message: "an enum's sample() returns a case, not an init; mark the case with @SampleCase instead",
            line: 5,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a mark in a struct without @Sample",
            source: """
                struct Account {
                    let id: UUID
                    @SampleInit init(id: UUID) {
                        self.id = id
                    }
                }
                """,
            message: "add @Sample to the type, because only @Sample reads this mark",
            line: 3,
            column: 5
        ),
    ]

    @Test("SampleInit refuses a mark that would be ignored, at the mark", arguments: refusedMarks)
    func refusesAMarkThatWouldBeIgnored(_ sample: SampleExpansionTests.Refused) {
        let (_, diagnostics) = SampleExpansion.expand(sample.source)

        let expected = ["\(sample.line):\(sample.column): understudy.error: @SampleInit: \(sample.message)"]
        #expect(diagnostics == expected)
    }
}

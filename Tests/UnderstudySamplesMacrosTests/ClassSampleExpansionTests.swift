//
//  ClassSampleExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// What a person writing `@Sample` on a class or an actor sees from the macro: a class it can build
/// is accepted, with a sample of the class's own type, and a class it can't build, or an actor, is
/// refused where the problem is, with what to do instead. What the samples hold is tested where the
/// compiler builds them, in `ClassSampleTests`.
@Suite("@Sample on a class accepts what it can build and explains what it can't")
struct ClassSampleExpansionTests {
    /// Each kind of class the macro can build: with one `init`, with one marked among several,
    /// generic, isolated to the main actor, and with no `init` and a value of its own for every
    /// stored property, whatever kind of property it is. What each sample holds is checked where
    /// the compiler builds the same shapes, in `ClassSampleTests`.
    static let accepted: [SampleExpansionTests.Accepted] = [
        SampleExpansionTests.Accepted(
            name: "a final class with one init",
            source: """
                @Sample
                final class Wallet {
                    let owner: String
                    init(owner: String) {
                        self.owner = owner
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a class with the init marked among several",
            source: """
                @Sample
                class Animal {
                    let name: String
                    @SampleInit
                    init(name: String) {
                        self.name = name
                    }
                    convenience init() {
                        self.init(name: "Rex")
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a generic class",
            source: """
                @Sample
                class Carton<Content, Label: Hashable> {
                    let count: Int
                    init(count: Int) {
                        self.count = count
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a main actor class",
            source: """
                @Sample
                @MainActor
                final class CartScreen {
                    let title: String
                    init(title: String) {
                        self.title = title
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a class with no init and a value of its own for every stored property",
            source: """
                @Sample
                final class Preferences {
                    static let defaultTheme = "light"
                    lazy var cache: [String] = []
                    let theme = "light"
                    var nickname: String?
                    var first, second: String?
                    var photo: Data!
                    var badge: Optional<String>
                    var count = 0 {
                        didSet {
                            print(count)
                        }
                    }
                    var doubled: Int {
                        count * 2
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a class with marks inside #if that set no parameter",
            source: """
                @Sample
                final class Wallet {
                    let owner: String
                    #if DEBUG
                    @SampleDefault(9) static let limit = 1
                    @SampleDefault("EUR") let currency = "EGP"
                    #endif
                    init(owner: String) {
                        self.owner = owner
                    }
                }
                """
        ),
        SampleExpansionTests.Accepted(
            name: "a class with no init and properties that may have a property wrapper",
            source: """
                @Sample
                final class Scoreboard {
                    @StartsAtZero var points: Int
                    @Wrappers.Clamped var level: Int
                    #if DEBUG
                    @StartsAtZero
                    #endif
                    var bonus: Int
                }
                """
        ),
    ]

    static let refused: [SampleExpansionTests.Refused] = [
        SampleExpansionTests.Refused(
            name: "a class with no init and a property with no value",
            source: """
                @Sample
                final class Preferences {
                    var nickname: String?
                    let theme: String
                }
                """,
            message: "give 'theme' an initial value, or declare an init for sample(...) to call, because "
                + "a class has no memberwise initializer",
            line: 4,
            column: 9
        ),
        SampleExpansionTests.Refused(
            name: "a class with no init and a let optional with no value",
            source: """
                @Sample
                final class Preferences {
                    let nickname: String?
                }
                """,
            message: "give 'nickname' an initial value, or declare an init for sample(...) to call, "
                + "because a class has no memberwise initializer",
            line: 3,
            column: 9
        ),
        SampleExpansionTests.Refused(
            name: "a class with no init and a SampleDefault",
            source: """
                @Sample
                final class Preferences {
                    @SampleDefault("dark") var theme = "light"
                }
                """,
            message: "'theme' isn't set by the init sample(...) calls, so this default has nowhere to go; "
                + "give that init a 'theme' parameter of the same type, or remove the mark",
            line: 3,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a class with no init and a main actor property with no value",
            source: """
                @Sample
                final class Preferences {
                    @MainActor var count: Int
                }
                """,
            message: "give 'count' an initial value, or declare an init for sample(...) to call, because "
                + "a class has no memberwise initializer",
            line: 3,
            column: 20
        ),
        SampleExpansionTests.Refused(
            name: "a SampleDefault two #if deep",
            source: """
                @Sample
                final class Preferences {
                    #if DEBUG
                    #if os(Linux)
                    @SampleDefault("dark") var theme = "light"
                    #endif
                    #endif
                }
                """,
            message: SampleExpansionTests.markInsideCondition,
            line: 5,
            column: 5
        ),
        SampleExpansionTests.Refused(
            name: "a class with no init and two properties of one type with no value",
            source: """
                @Sample
                final class Profile {
                    var first, second: String
                }
                """,
            message: "give 'first' an initial value, or declare an init for sample(...) to call, because "
                + "a class has no memberwise initializer",
            line: 3,
            column: 9
        ),
        SampleExpansionTests.Refused(
            name: "an actor",
            source: """
                @Sample
                actor Inventory {
                    let count: Int
                }
                """,
            message: "an actor gets no sample(...) yet; attach it to a struct, a class or an enum, whose "
                + "values a test can build in one plain call",
            line: 1,
            column: 1
        ),
        SampleExpansionTests.Refused(
            name: "a protocol",
            source: """
                @Sample
                protocol Inventory {
                    var count: Int { get }
                }
                """,
            message: "attach it to a struct, a class or an enum; sample() builds a struct or a class with "
                + "an initializer and an enum with one of its cases",
            line: 1,
            column: 1
        ),
    ]

    /// Each way a class is declared, and the access level its sample must have. An open class's
    /// static members can't be open, so they are public.
    static let visibilities: [(declaration: String, access: String?)] = [
        ("open class", "public"),
        ("public final class", "public"),
        ("package class", "package"),
        ("class", nil),
    ]

    /// Each `init` that `sample(...)` can't call, as written in a class, and why.
    static let uncallable: [(initializer: String, reason: String)] = [
        ("init?(owner: String)", "a failable init"),
        ("init(owner: String) throws", "a throwing init"),
        ("init(owner: String) async", "an async init"),
        ("init<Owner>(owner: Owner)", "a generic init"),
    ]

    @Test("Sample accepts every class it can build, without a diagnostic", arguments: accepted)
    func acceptsEveryClassItCanBuild(_ sample: SampleExpansionTests.Accepted) {
        let (expanded, diagnostics) = SampleExpansion.expand(sample.source)

        #expect(diagnostics.isEmpty)
        #expect(!expanded.hasError)
    }

    /// A test that imports the module without `@testable` can call the sample and the samples of
    /// an open, public or package class, and an internal class's stay internal.
    @Test("The sample and the samples are as visible as their class", arguments: visibilities)
    func sampleIsAsVisibleAsItsClass(declaration: String, access: String?) throws {
        let (expanded, _) = SampleExpansion.expand(
            """
            @Sample
            \(declaration) Wallet {
                let owner: String
                init(owner: String) {
                    self.owner = owner
                }
            }
            """
        )

        let sample = try #require(SampleExpansion.writtenFunction(named: "sample", in: expanded))
        let samples = try #require(SampleExpansion.writtenFunction(named: "samples", in: expanded))
        #expect(SampleExpansion.accessLevel(of: sample) == access)
        #expect(SampleExpansion.accessLevel(of: samples) == access)
    }

    @Test("Sample refuses a class's init it can't call, at the init, with the reason", arguments: uncallable)
    func refusesAClassInitItCannotCall(initializer: String, reason: String) {
        let (_, diagnostics) = SampleExpansion.expand(
            """
            @Sample
            final class Wallet {
                let owner: String
                \(initializer) {
                    fatalError()
                }
            }
            """
        )

        let message =
            "@Sample: sample(...) can't call \(reason), because it builds its value in one plain call; "
            + "mark another init with @SampleInit, or add one that isn't"
        let expected = ["4:5: understudy.error: \(message)"]
        #expect(diagnostics == expected)
    }

    @Test("Sample refuses a class it can't build, and an actor, where the problem is", arguments: refused)
    func refusesWhatItCannotBuild(_ sample: SampleExpansionTests.Refused) {
        let (_, diagnostics) = SampleExpansion.expand(sample.source)

        let expected = ["\(sample.line):\(sample.column): understudy.error: @Sample: \(sample.message)"]
        #expect(diagnostics == expected)
    }
}

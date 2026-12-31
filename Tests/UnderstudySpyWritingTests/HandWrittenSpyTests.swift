//
//  HandWrittenSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudySpyWriting

/// A spy the test target already declares by hand, such as one kept while moving to the plugin:
/// the scanner steps aside wherever that one is compiled, and says so.
@Suite("A spy the test target writes by hand replaces the written one where it is compiled")
struct HandWrittenSpyTests {
    @Test("A spy whose name the test target already declares is skipped, with a remark")
    func existingSpyNameIsSkipped() {
        let spies = scan(
            "// understudy:spy\nprotocol TokenCache {\n    func token() -> String\n}",
            declaring: ["TokenCacheSpy"]
        )

        #expect(!spies.internalSpies.contains("TokenCacheSpy"))
        #expect(spies.list.marked.isEmpty)
        let expectedNames = ["TokenCache"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
        let expected = [
            "Domain/Storage.swift:2:10: remark: the test target already declares 'TokenCacheSpy', so no spy is "
                + "written for 'TokenCache'; remove that one to use the written spy"
        ]
        #expect(spies.problems.map(\.description) == expected)
    }

    @Test("A protocol whose spy the test target writes by hand isn't refused for what the macro can't write")
    func handWrittenSpyReplacesARefusedProtocol() {
        let spies = scan(
            "// understudy:spy\nprotocol Counter {\n    mutating func increment()\n}",
            declaring: ["CounterSpy"]
        )

        let expected = [
            "Domain/Storage.swift:2:10: remark: the test target already declares 'CounterSpy', so no spy is "
                + "written for 'Counter'; remove that one to use the written spy"
        ]
        #expect(spies.problems.map(\.description) == expected)
        let expectedNames = ["Counter"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
    }

    @Test("A skipped spy lists no parents: the test target's own spy answers them")
    func skippedSpyListsNoParents() {
        let spies = scan(
            "// understudy:spy\nprotocol CachedStore: Store {\n    func clear()\n}",
            declaring: ["CachedStoreSpy"]
        )

        #expect(spies.list.parents.isEmpty)
    }

    @Test("A spy the test target declares under #if is written everywhere else, and still lists its parents")
    func conditionalHandWrittenSpyStepsAsideThere() {
        let conditional = ["CachedStoreSpy": ["os(macOS)"]]
        let names = DeclaredTypeNames(everywhere: Set<String>(), conditional: conditional)

        let spies = scan(
            """
            #if canImport(Darwin) || os(Linux)
            // understudy:spy
            protocol CachedStore: Store {
                func clear()
            }
            #endif
            """,
            declaring: names
        )

        #expect(spies.internalSpies.contains("#if (canImport(Darwin) || os(Linux)) && !(os(macOS))\n"))
        #expect(spies.internalSpies.contains("final class CachedStoreSpy"))
        let expectedNames = ["CachedStore"]
        #expect(spies.list.marked.map(\.name) == expectedNames)
        // Written somewhere, so a child may forward to it: the compiler judges where the two meet.
        #expect(spies.list.replaced.isEmpty)
        let expectedParents = ["Store"]
        #expect(spies.list.parents.map(\.name) == expectedParents)
        let expected = [
            "Domain/Storage.swift:3:10: remark: the test target declares 'CachedStoreSpy' under `#if os(macOS)`, so "
                + "the spy for 'CachedStore' is written only where that one isn't"
        ]
        #expect(spies.problems.map(\.description) == expected)
    }

    @Test("A spy the test target declares under the protocol's own #if replaces it whole: no spy, no listing")
    func handWrittenSpyUnderTheSameConditionReplacesIt() {
        let handWritten = ["DockSpy": ["os(macOS)"]]
        let spies = scan(
            "#if os(macOS)\n// understudy:spy\nprotocol Dock: Store {\n    func open()\n}\n#endif",
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: handWritten)
        )

        #expect(!spies.internalSpies.contains("DockSpy"))
        #expect(spies.list.marked.isEmpty)
        #expect(spies.list.parents.isEmpty)
        let expectedNames = ["Dock"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
    }

    @Test("A spy declared under the protocol's #if parts in another order, or fewer of them, replaces it whole")
    func handWrittenSpyUnderReorderedConditionsReplacesIt() {
        let handWritten = ["DockSpy": ["os(Linux) && DEBUG"], "PierSpy": ["DEBUG"]]
        let source = """
            #if DEBUG && os(Linux)
            // understudy:spy
            protocol Dock {
                mutating func open()
            }
            // understudy:spy
            protocol Pier {}
            #endif
            """
        let spies = scan(source, declaring: DeclaredTypeNames(everywhere: Set(), conditional: handWritten))

        #expect(spies.problems.allSatisfy { problem in problem.severity == .remark })
        let expectedNames = ["Dock", "Pier"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
    }

    @Test(
        "Hand-written spies in branches that together cover every build replace a protocol whole",
        arguments: [
            ["FEATURE", "!(FEATURE)"],
            ["!FEATURE", "FEATURE"],
            ["!DEBUG || TESTING", "!(!DEBUG || TESTING)"],
            ["os(macOS)", "!(os(macOS)) && (os(Linux))", "!(os(macOS)) && !(os(Linux))"],
            ["(A && B)", "!((A && B))"],
            ["(A && B)", "!((A && B)) && C", "!((A && B)) && !(C)"],
            ["A", "B", "!A && !B"],
            ["true"],
        ]
    )
    func handWrittenSpiesInEveryBranchReplaceARefusedProtocol(branches: [String]) {
        let spies = scan(
            "// understudy:spy\nprotocol Counter {\n    mutating func increment()\n}",
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: ["CounterSpy": branches])
        )

        #expect(spies.problems.allSatisfy { problem in problem.severity == .remark })
        let expectedNames = ["Counter"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
    }

    @Test("Hand-written spies in branches that leave a build uncovered don't replace a protocol whole")
    func handWrittenSpiesInSomeBranchesStepAside() {
        let branches = ["os(macOS)", "!(os(macOS)) && (os(Linux))"]
        let spies = scan(
            "// understudy:spy\nprotocol Counter {\n    func increment()\n}",
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: ["CounterSpy": branches])
        )

        #expect(spies.list.replaced.isEmpty)
        #expect(spies.internalSpies.contains("CounterSpy"))
    }

    @Test("A 16-branch #elseif ladder of hand-written spies replaces a protocol whole only with its #else")
    func longLadderOfHandWrittenSpiesReplacesOnlyWithItsElse() {
        let flags = (1...15).map { number in "FLAG\(number)" }
        let branches = flags.indices.map { index in
            (flags[..<index].map { flag in "!(\(flag))" } + [flags[index]]).joined(separator: " && ")
        }
        let elseBranch = flags.map { flag in "!(\(flag))" }.joined(separator: " && ")
        let protocolSource = "// understudy:spy\nprotocol Counter {\n    func increment()\n}"

        let covered = scan(
            protocolSource,
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: ["CounterSpy": branches + [elseBranch]])
        )
        let uncovered = scan(
            protocolSource,
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: ["CounterSpy": branches])
        )

        let expectedNames = ["Counter"]
        #expect(covered.list.replaced.map(\.name) == expectedNames)
        #expect(uncovered.list.replaced.isEmpty)
        #expect(uncovered.internalSpies.contains("CounterSpy"))
    }

    @Test("Hand-written spies under 16 conditions are still tried every way")
    func handWrittenSpiesUnderSixteenConditionsReplaceAProtocol() {
        let anyFlag = (1...16).map { number in "FLAG\(number)" }.joined(separator: " || ")
        let branches = [anyFlag, "!(\(anyFlag))"]
        let spies = scan(
            "// understudy:spy\nprotocol Counter {\n    func increment()\n}",
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: ["CounterSpy": branches])
        )

        let expectedNames = ["Counter"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
    }

    @Test("A spy declared for either of two platforms replaces a protocol compiled for one of them")
    func handWrittenSpyForMorePlatformsReplacesIt() {
        let handWritten = ["DockSpy": ["os(Linux) || os(macOS)"]]
        let spies = scan(
            "#if os(macOS)\n// understudy:spy\nprotocol Dock {\n    func open()\n}\n#endif",
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: handWritten)
        )

        let expectedNames = ["Dock"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
    }

    @Test("A spy that steps aside for a hand-written one and for @GenerateSpies says both, in that order")
    func bothReasonsToStepAsideAreNamed() {
        let spies = scan(
            "// understudy:spy\n#if FEATURE\n@GenerateSpies\n#endif\nprotocol Dock {\n    func open()\n}",
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: ["DockSpy": ["os(macOS)"]])
        )

        let expected = [
            "Domain/Storage.swift:5:10: remark: the test target declares 'DockSpy' under `#if os(macOS)`, so the spy "
                + "for 'Dock' is written only where that one isn't",
            "Domain/Storage.swift:5:10: remark: 'Dock' has @GenerateSpies under `#if FEATURE`, so "
                + "`// understudy:spy` writes its spy only where that condition doesn't hold",
        ]
        #expect(spies.problems.map(\.description) == expected)
    }

    @Test("Hand-written spies under more than 16 conditions aren't tried every way: the spy steps aside where they are")
    func handWrittenSpiesUnderTooManyConditionsStepAside() {
        let flags = (1...17).map { number in "FLAG\(number)" }
        let branches = flags + [flags.map { flag in "!(\(flag))" }.joined(separator: " && ")]
        let spies = scan(
            "// understudy:spy\nprotocol Counter {\n    func increment()\n}",
            declaring: DeclaredTypeNames(everywhere: Set(), conditional: ["CounterSpy": branches])
        )

        #expect(spies.list.replaced.isEmpty)
        #expect(spies.internalSpies.contains("CounterSpy"))
    }

    @Test("A hand-written spy replaces a protocol whose name is escaped with backticks")
    func handWrittenSpyReplacesAnEscapedProtocol() {
        let handWritten: Set = ["DockSpy"]
        let underNoCondition: [String: [String]] = [:]
        let spies = scan(
            "// understudy:spy\nprotocol `Dock` {\n    mutating func open()\n}",
            declaring: DeclaredTypeNames(everywhere: handWritten, conditional: underNoCondition)
        )

        #expect(spies.problems.allSatisfy { problem in problem.severity == .remark })
        let expectedNames = ["Dock"]
        #expect(spies.list.replaced.map(\.name) == expectedNames)
    }

    /// The scan of one file of the module `Domain` holding `source`, for a test target that
    /// declares `names`.
    private func scan(_ source: String, declaring names: DeclaredTypeNames) -> ModuleSpies {
        SpyScanner.spies(
            of: "Domain",
            in: [SpySource(path: "Domain/Storage.swift", text: source)],
            skipping: names,
            nonisolated: true
        )
    }
}

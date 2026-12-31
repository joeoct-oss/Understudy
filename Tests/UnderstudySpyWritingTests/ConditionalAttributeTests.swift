//
//  ConditionalAttributeTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudySpyWriting

/// What a test author gets when an attribute the scanner reads sits under `#if`: `@GenerateSpies`
/// on a marked protocol, and an attribute on an import the spies' file copies.
@Suite("Attributes under #if are read the way the compiler reads them")
struct ConditionalAttributeTests {
    @Test("A marked protocol with @GenerateSpies under #if gets its spy only where that #if doesn't hold")
    func protocolWithTheMacroUnderAnIfKeepsItsSpyElsewhere() {
        let spies = scan(
            "// understudy:spy\n#if FEATURE\n@GenerateSpies\n#endif\nprotocol Clock {\n    func now() -> Int\n}\n\n"
                + "#if DEBUG\n@GenerateSpies\n#elseif TESTING\n#if os(Linux)\n@GenerateSpies\n#endif\n#else\n#endif\n"
                + "protocol Timer {}\n\n// understudy:spy\n#if A || B\n#if C || D\n@GenerateSpies\n#endif\n#endif\n"
                + "protocol Gauge {}"
        )

        #expect(spies.internalSpies.contains("#if !(FEATURE)\n"))
        #expect(spies.internalSpies.contains("final class ClockSpy"))
        #expect(spies.internalSpies.contains("#if !((A || B) && (C || D))\n"))
        let expectedNames = ["Clock", "Timer", "Gauge"]
        #expect(spies.list.macroSpied == expectedNames)
        let expected = [
            "Domain/Storage.swift:5:10: remark: 'Clock' has @GenerateSpies under `#if FEATURE`, so "
                + "`// understudy:spy` writes its spy only where that condition doesn't hold",
            "Domain/Storage.swift:25:10: remark: 'Gauge' has @GenerateSpies under `#if (A || B) && (C || D)`, so "
                + "`// understudy:spy` writes its spy only where that condition doesn't hold",
        ]
        #expect(spies.problems.map(\.description) == expected)
    }

    @Test("An import with an attribute under #if keeps #endif on its own line")
    func importWithAnAttributeUnderAnIfKeepsItsLines() {
        let spies = scan(
            "#if compiler(>=6.0)\n@preconcurrency\n#endif\nimport Dispatch\n"
                + "@_spi(Streaming) #if DEBUG\n@testable\n#endif\n"
                + "#if os(Linux)\n@preconcurrency\n#endif\nimport Media\n\n"
                + "// understudy:spy\nprotocol Clock {}"
        )

        #expect(spies.internalSpies.contains("\n#if compiler(>=6.0)\n@preconcurrency\n#endif\nimport Dispatch\n"))
        let media =
            "\n@_spi(Streaming)\n#if DEBUG\n@testable\n#endif\n#if os(Linux)\n@preconcurrency\n#endif\nimport Media\n"
        #expect(spies.internalSpies.contains(media))
    }

    @Test("A global actor under #if isn't copied to the spy, which stays nonisolated in every build")
    func globalActorUnderAnIfIsNotCopied() {
        let spies = scan(
            "// understudy:spy\n#if FEATURE\n@MainActor\n#endif\nprotocol Clock {\n    func now() -> Int\n}"
        )

        #expect(spies.problems.isEmpty)
        #expect(spies.internalSpies.contains("nonisolated final class ClockSpy"))
        #expect(!spies.internalSpies.contains("@MainActor"))
    }

    @Test(
        "An import's attribute that is about its own module isn't copied",
        arguments: ["@_exported", "@_implementationOnly", "@_spiOnly"]
    )
    func attributeAboutItsOwnModuleIsLeftOut(attribute: String) {
        let spies = scan(
            "\(attribute) import Media\n@preconcurrency \(attribute) import Dispatch\nimport Media\n\n"
                + "// understudy:spy\nprotocol Clock {}"
        )

        #expect(!spies.internalSpies.contains(attribute))
        #expect(spies.internalSpies.ranges(of: "import Media\n").count == 1)
        #expect(spies.internalSpies.contains("\n@preconcurrency import Dispatch\n"))
    }

    @Test("Two modules whose spies step aside for each other's @GenerateSpies under #if don't clash")
    func spiesSteppingAsideForEachOtherDontClash() {
        let domain = scan("// understudy:spy\n#if FEATURE\n@GenerateSpies\n#endif\nprotocol Store {}")
        let storage = scan(
            "// understudy:spy\n#if !FEATURE\n@GenerateSpies\n#endif\nprotocol Store {}",
            module: "Storage"
        )
        let lists = [domain.list, storage.list]

        let problems = SpyListCheck.problems(in: lists)

        let domainConditions = [["!(FEATURE)"]]
        let storageConditions = [["!(!FEATURE)"]]
        #expect(domain.list.marked.map(\.conditions) == domainConditions)
        #expect(storage.list.marked.map(\.conditions) == storageConditions)
        #expect(problems.isEmpty)
    }

    @Test("A spy with nothing to step aside for still clashes with another module's spy of its name")
    func spiesWithNothingToStepAsideForStillClash() {
        let domain = scan("// understudy:spy\nprotocol Store {}")
        let storage = scan(
            "// understudy:spy\n#if FEATURE\n@GenerateSpies\n#endif\nprotocol Store {}",
            module: "Storage"
        )
        let lists = [domain.list, storage.list]

        let problems = SpyListCheck.problems(in: lists)

        let expectedPaths = ["Domain/Storage.swift", "Storage/Storage.swift"]
        #expect(problems.map(\.place.path) == expectedPaths)
    }

    @Test(
        "A marked protocol with @GenerateSpies under #if in every build gets no spy, so another module's doesn't clash"
    )
    func protocolWithTheMacroInEveryBuildGetsNoSpy() {
        let domain = scan(
            "// understudy:spy\n#if FEATURE\n@GenerateSpies\n#else\n@GenerateSpies\n#endif\nprotocol Store {}"
        )
        let storage = scan("// understudy:spy\nprotocol Store {}", module: "Storage")
        let lists = [domain.list, storage.list]

        let problems = SpyListCheck.problems(in: lists)

        #expect(!domain.internalSpies.contains("StoreSpy"))
        #expect(domain.list.marked.isEmpty)
        let expectedNames = ["Store"]
        #expect(domain.list.macroSpied == expectedNames)
        let expected = [
            "Domain/Storage.swift:7:10: remark: 'Store' has @GenerateSpies under `#if` in every build, so "
                + "`// understudy:spy` writes no spy for it"
        ]
        #expect(domain.problems.map(\.description) == expected)
        #expect(problems.isEmpty)
    }

    @Test(
        "A marked protocol whose @GenerateSpies under #if and hand-written spy under #if cover every build gets no spy"
    )
    func protocolWithTheMacroAndAHandWrittenSpyCoveringEveryBuildGetsNoSpy() {
        let source = "// understudy:spy\n#if FEATURE\n@GenerateSpies\n#endif\nprotocol Store {}"
        let conditions = ["StoreSpy": ["!FEATURE"]]
        let everywhere: Set<String> = []
        let handWritten = DeclaredTypeNames(everywhere: everywhere, conditional: conditions)
        let sources = [SpySource(path: "Domain/Storage.swift", text: source)]

        let spies = SpyScanner.spies(
            of: "Domain",
            in: sources,
            skipping: handWritten,
            nonisolated: true
        )

        #expect(!spies.internalSpies.contains("StoreSpy"))
        #expect(spies.list.marked.isEmpty)
    }

    @Test("A marked protocol the macro refuses is still an error when @GenerateSpies under #if covers every build")
    func refusedProtocolWithTheMacroInEveryBuildIsStillAnError() {
        let spies = scan(
            "// understudy:spy\n#if FEATURE\n@GenerateSpies\n#else\n@GenerateSpies\n#endif\n"
                + "protocol Counter {\n    mutating func increment()\n}"
        )

        let severities = spies.problems.map(\.severity.rawValue)
        let expected = ["error"]
        #expect(severities == expected)
    }

    /// The scan of one file of `module` holding `source`.
    private func scan(_ source: String, module: String = "Domain") -> ModuleSpies {
        SpyScanner.spies(
            of: module,
            in: [SpySource(path: "\(module)/Storage.swift", text: source)],
            nonisolated: true
        )
    }
}

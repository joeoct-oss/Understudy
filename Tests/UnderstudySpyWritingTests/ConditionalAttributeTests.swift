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

    /// The scan of one file of the module `Domain` holding `source`.
    private func scan(_ source: String) -> ModuleSpies {
        SpyScanner.spies(of: "Domain", in: [SpySource(path: "Domain/Storage.swift", text: source)], nonisolated: true)
    }
}

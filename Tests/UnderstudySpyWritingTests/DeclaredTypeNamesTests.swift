//
//  DeclaredTypeNamesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudySpyWriting

/// The names a test target declares, which the plugin reads so a spy it already has by hand isn't
/// written a second time.
@Suite("The test target's names are its top-level types")
struct DeclaredTypeNamesTests {
    @Test("Every kind of top-level type counts, private ones too; members, functions, extensions and blocks don't")
    func declaredNamesAreTopLevelTypes() {
        let names = DeclaredTypeNames.names(
            in: [
                SpySource(
                    path: "Tests/StoreTests.swift",
                    text: """
                        final class TokenCacheSpy {
                            struct Inner {}
                        }
                        struct StoreTests {}
                        enum Samples {
                            case first
                        }
                        actor LedgerDouble {}
                        protocol Probe {}
                        typealias Answer = Int
                        private struct HiddenSpy {}
                        struct `EscapedSpy` {}
                        #if os(macOS)
                        struct DockSpy {}
                        #elseif os(iOS)
                        struct DockSpy {}
                        struct StoreTests {}
                        #endif
                        extension String {
                            struct Hidden {}
                        }
                        func helper() {
                            struct Local {}
                        }
                        let shared = { struct Captured {} }
                        do {
                            struct InBlock {}
                        }
                        switch 1 {
                        default:
                            struct InCase {}
                        }
                        """
                ),
                SpySource(path: "Tests/MoreTests.swift", text: "struct StoreTests {}\nstruct Another {}"),
            ]
        )

        let expected = DeclaredTypeNames(
            everywhere: [
                "Another", "Answer", "EscapedSpy", "HiddenSpy", "LedgerDouble", "Probe", "Samples", "StoreTests",
                "TokenCacheSpy",
            ],
            conditional: ["DockSpy": ["!(os(macOS)) && os(iOS)", "os(macOS)"]]
        )
        #expect(names == expected)
    }

    @Test("The names read back from the lines test-names writes, each conditional place on its own line")
    func namesReadBackFromLines() {
        let names = DeclaredTypeNames(
            everywhere: ["StoreSpy", "CacheSpy"],
            conditional: ["DockSpy": ["os(macOS)", "os(iOS)"], "CacheSpy": ["os(Linux)"]]
        )

        let lines = names.lines

        let expected = ["CacheSpy", "StoreSpy", "DockSpy\tos(iOS)", "DockSpy\tos(macOS)"]
        #expect(lines == expected)
        #expect(DeclaredTypeNames(lines: lines) == names)
    }

    @Test("A file that starts with a spy's name, with no keyword before it, is no place a spy is declared")
    func spyNameAtTheStartDeclaresNone() {
        let sources = [
            SpySource(path: "Tests/main.swift", text: "StoreSpy().open()\nstruct Unread {}"),
            SpySource(path: "Tests/StoreSpy.swift", text: "struct StoreSpy {}"),
        ]

        let names = DeclaredTypeNames.names(whereSpiesMayBeIn: sources)

        let expected: DeclaredTypeNames = ["StoreSpy"]
        #expect(names == expected)
    }

    @Test(
        "A spy is found whatever blank stands before its name",
        arguments: [" ", "\t", "\n", "\r\n", "\u{0B}", "\u{0C}"]
    )
    func spyIsFoundAfterAnyBlank(blank: String) {
        let sources = [SpySource(path: "Tests/StoreSpy.swift", text: "struct\(blank)StoreSpy {}")]

        let names = DeclaredTypeNames.names(whereSpiesMayBeIn: sources)

        let expected: DeclaredTypeNames = ["StoreSpy"]
        #expect(names == expected)
    }
}

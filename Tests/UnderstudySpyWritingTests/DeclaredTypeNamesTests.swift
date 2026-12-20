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
    @Test("Every kind of top-level type counts, under #if too; members, functions and extensions don't")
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
                        #if os(macOS)
                        struct DockSpy {}
                        #endif
                        extension String {
                            struct Hidden {}
                        }
                        func helper() {
                            struct Local {}
                        }
                        let shared = { struct Captured {} }
                        """
                ),
                SpySource(path: "Tests/MoreTests.swift", text: "struct StoreTests {}\nstruct Another {}"),
            ]
        )

        let expected = [
            "Another", "Answer", "DockSpy", "LedgerDouble", "Probe", "Samples", "StoreTests", "TokenCacheSpy",
        ]
        #expect(names == expected)
    }
}

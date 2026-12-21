//
//  SpyMarkerTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudySpyWriting

/// Which files the scanner reads for the marker: every file that could hold it or a near miss.
@Suite("The scanner reads every file that could hold the marker or a near miss")
struct SpyMarkerTests {
    @Test("A near miss with a space inside the word is read too, in a file that never names understudy")
    func spacedNearMissIsRead() {
        let source = SpySource(path: "Domain/Storage.swift", text: "// under study:spy\nprotocol First {}")

        let spies = SpyScanner.spies(of: "Domain", in: [source])

        let expected = [
            "Domain/Storage.swift:1:1: warning: '// under study:spy' looks like the spy marker, which is written "
                + "exactly `// understudy:spy`, so no spy is written for it"
        ]
        #expect(spies.problems.map(\.description) == expected)
    }
}

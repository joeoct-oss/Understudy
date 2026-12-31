//
//  StatusItemTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if os(macOS)
    import AppKit
    import MenuBar
    import Testing
    import Understudy

    // The test target links MenuBar on macOS only, so its spy is there on macOS only.

    @Suite struct StatusItemTests {
        @Test("A framework linked for one platform gets its spies on that platform")
        func platformOnlyFrameworkHasASpy() {
            let item = StatusItemSpy()
            let shownTitles = ["Mona"]

            item.show("Mona", in: .labelColor)

            #expect(item.showSpy.calls.map(\.title) == shownTitles)
        }
    }
#endif

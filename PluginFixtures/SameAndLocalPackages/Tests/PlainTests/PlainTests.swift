//
//  PlainTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

@Suite struct PlainTests {
    @Test("A test target that tests no module runs the plugin and builds")
    func targetWithNoModuleBuilds() {
        let saved = Spy<Int, Void>()

        saved(4)

        #expect(saved.callCount == 1)
    }
}

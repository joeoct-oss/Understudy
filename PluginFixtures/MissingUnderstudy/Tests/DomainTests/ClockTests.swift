//
//  ClockTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Testing

@Suite struct ClockTests {
    @Test("Never runs: the plugin stops this target's build because it lacks Understudy")
    func neverBuilds() {
        #expect(Bool(true))
    }
}

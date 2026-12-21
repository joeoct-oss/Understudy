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
    @Test func neverBuilds() {
        #expect(Bool(true))
    }
}

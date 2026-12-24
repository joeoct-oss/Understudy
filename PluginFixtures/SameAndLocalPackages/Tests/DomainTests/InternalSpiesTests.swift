//
//  InternalSpiesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

@Suite struct InternalSpiesTests {
    @Test("An internal protocol gets a spy, which imports its module with @testable itself")
    func internalProtocolHasASpy() {
        let noon = Date(timeIntervalSince1970: 43_200)
        let clock = ClockSpy(now: noon)

        #expect(clock.now() == noon)
    }
}

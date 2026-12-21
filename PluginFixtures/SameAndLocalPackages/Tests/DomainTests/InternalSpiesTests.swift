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

@testable import Domain

@Suite struct InternalSpiesTests {
    @Test func internalProtocolHasASpy() {
        let noon = Date(timeIntervalSince1970: 43_200)
        let clock = ClockSpy(now: noon)

        #expect(clock.now() == noon)
    }
}

//
//  SwiftTestingReports.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Problems found in a Swift Testing test, which hears each one once, as it always did.
struct SwiftTestingReports {
    /// A spy the test expects one call of.
    private let chargeSpy: Spy<Int, Void>

    init() {
        chargeSpy = Spy()
    }

    @Test
    func problem() {
        chargeSpy.expect(20)
        // reports: expected 1 call with 20, got 0 calls
        chargeSpy.verify()
    }

    @Test
    func problemInADetachedTask() async {
        chargeSpy.expect(20)
        await Task.detached { [chargeSpy] in
            // reports: expected 1 call with 20, got 0 calls
            _ = chargeSpy.verify()
        }
        .value
    }
}

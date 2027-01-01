//
//  SpyReports.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

import Testing
import Understudy
import XCTest

/// Problems of a spy, each found in an XCTest test.
final class SpyReports: XCTestCase {
    func testUnmetExpectation() {
        let chargeSpy = Spy<Int, Void>()
        chargeSpy.expect(20)
        // reports: expected 1 call with 20, got 0 calls
        chargeSpy.verify()
    }

    func testUnexpectedCall() {
        let chargeSpy = Spy<Int, Void>()
        chargeSpy.expectNoCalls()
        chargeSpy(20)
        // reports: unexpected call with 20
        chargeSpy.verify()
    }

    func testProblemInATeardownBlock() {
        let chargeSpy = Spy<Int, Void>()
        chargeSpy.expect(20)
        addTeardownBlock {
            // reports: expected 1 call with 20, got 0 calls
            chargeSpy.verify()
        }
    }

    func testProblemInADetachedTask() async {
        let chargeSpy = Spy<Int, Void>()
        chargeSpy.expect(20)
        await Task.detached {
            // reports: expected 1 call with 20, got 0 calls
            _ = chargeSpy.verify()
        }
        .value
    }

    /// On a Mac, XCTest stops the test at its first failure, whoever reports it. On Linux it goes
    /// on. The test isn't `async`: after one that is, XCTest on a Mac runs no other test.
    func testTwoProblemsWhenTheTestStopsAtAFailure() {
        let chargeSpy = Spy<Int, Void>()
        continueAfterFailure = false
        chargeSpy.expect(20)
        chargeSpy.expect(30)
        // reports: expected 1 call with 20, got 0 calls
        // reports on Linux: expected 1 call with 30, got 0 calls
        chargeSpy.verify()
    }

    func testNoProblem() {
        let chargeSpy = Spy<Int, Void>()
        chargeSpy.expect(20)
        chargeSpy(20)
        chargeSpy.verify()
    }
}

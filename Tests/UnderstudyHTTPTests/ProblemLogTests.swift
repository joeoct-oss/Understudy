//
//  ProblemLogTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing

@testable import UnderstudyHTTP

/// A server's problem log keeps each problem for the server's next report, and once the server is
/// gone it reports each new one at once, so an answer that finishes late is never lost.
@Suite("A server's problem log loses no problem")
struct ProblemLogTests {
    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let problemLog = ProblemLog()

    @Test("A problem waits for the next report, which reports it once")
    func problemWaitsForTheNextReport() {
        let problemSite = #_sourceLocation
        problemLog.record("The answer didn't encode", at: problemSite)

        let keptProblems = ["The answer didn't encode"]
        withKnownIssue {
            #expect(problemLog.report() == keptProblems)
        } matching: { issue in
            issue.sourceLocation == problemSite
        }
        #expect(problemLog.report().isEmpty)
    }

    @Test("Once the log is closed, a new problem is reported at once, at its own line")
    func problemAfterClosingIsReportedAtOnce() {
        problemLog.close()
        let problemSite = #_sourceLocation

        withKnownIssue {
            problemLog.record("The answer didn't encode", at: problemSite)
        } matching: { issue in
            issue.sourceLocation == problemSite
        }
        #expect(problemLog.report().isEmpty)
    }
}

//
//  Verification.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(Testing)
    import Testing

    #if compiler(<6.4) && canImport(XCTest)
        import XCTest
    #endif

    /// Where a strict spy's report points: the line of the test that verifies it.
    public typealias VerificationLocation = SourceLocation

    /// Reports each of `problems` at `location`, and gives them back.
    func report(_ problems: [String], at location: VerificationLocation) -> [String] {
        for problem in problems {
            reportProblem(problem, at: location)
        }
        return problems
    }

    /// Fails the running test with `problem`, at `location`, whether it is a Swift Testing test or
    /// an XCTest one.
    ///
    /// From Swift 6.4 on, XCTest hears a Swift Testing issue by itself. Before it, an issue leaves
    /// an XCTest test passing, so `XCTFail` reports it there. `XCTFail` takes only a file name
    /// written in the source, so the failure points at the line below and its message ends with
    /// `location`.
    package func reportProblem(_ problem: String, at location: SourceLocation) {
        Issue.record(Comment(rawValue: problem), sourceLocation: location)
        #if compiler(<6.4) && canImport(XCTest)
            // There is no current test in an XCTest test, and in a detached task of a Swift Testing
            // one, where `XCTFail` does nothing.
            if Test.current == nil {
                XCTFail("\(problem) (\(location))")
            }
        #endif
    }
#endif

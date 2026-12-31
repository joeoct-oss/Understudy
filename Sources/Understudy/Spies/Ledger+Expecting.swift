//
//  Ledger+Expecting.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

extension Ledger {
    /// Every one of `expected` that `calls` doesn't meet, then every call none of them accepts,
    /// each with the `expect` it is about.
    static func problems(in calls: [Input], expecting expected: [Expectation]) -> [VerificationProblem] {
        let missed = expected.enumerated().compactMap { index, expectation -> VerificationProblem? in
            let count = calls.filter(expectation.matches).count
            guard !expectation.count.isMet(by: count) else {
                return nil
            }
            let message = expectation.count.problem(got: count, with: expectation.description)
            return VerificationProblem(id: .unmet(index, calls: count), message: message, site: expectation.site)
        }
        let unexpected = calls.enumerated().filter { _, input in
            !expected.contains { expectation in expectation.matches(input) }
        }.map { index, input in
            let message = "unexpected call with \(String(describing: input))"
            return VerificationProblem(id: .unexpected(index), message: message, site: nil)
        }
        return missed + unexpected
    }

    /// Expects `count` calls that `matches` accepts, set at `site`, named "a matching input" in a
    /// report: the `where:` form of each spy's `expect`.
    func expect(_ count: CallCount, where matches: @escaping (Input) -> Bool, site: ExpectationSite?) {
        expect(Expectation(matches: matches, count: count, description: "a matching input", site: site))
    }
}

// Constraint: `Input: Equatable`, because the expectation matches a call by equality.
extension Ledger where Input: Equatable {
    /// Expects `count` calls with `input`, set at `site`, named by `input` in a report: the input
    /// form of each spy's `expect`.
    func expect(_ count: CallCount, of input: Input, site: ExpectationSite?) {
        let description = String(describing: input)
        let matches: (Input) -> Bool = { recorded in recorded == input }
        expect(Expectation(matches: matches, count: count, description: description, site: site))
    }
}

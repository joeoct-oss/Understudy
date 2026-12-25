//
//  Ledger+Expecting.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

extension Ledger {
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

//
//  EndsWithTest.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Something `.verifiesMocks` finishes when the test ends, so no task keeps waiting on it: an open
/// stream feed.
///
/// Constraint: `AnyObject`, so the list holds the thing itself, not a copy.
protocol EndsWithTest: AnyObject {
    /// Finishes whatever the test left open.
    func endWithTest()
}

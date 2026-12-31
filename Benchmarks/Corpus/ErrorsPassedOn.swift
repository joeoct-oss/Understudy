//
//  ErrorsPassedOn.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// Functions that throw what their caller's closure throws: `rethrows`, and a generic typed throw.
@GenerateSpies
protocol Pipeline {
    func each(_ body: (String) throws -> Void) rethrows
    func first(where matches: (String) throws -> Bool) rethrows -> String?
    func check<Failure: Error>(_ step: String, orThrow error: Failure) throws(Failure) -> Int
}

//
//  InoutAndAutoclosures.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// Parameters a spy can't only record: `inout`, `@autoclosure`, and an escaping closure.
@GenerateSpies
protocol Workshop {
    func polish(_ name: inout String)
    func count(_ name: String, into copies: inout Int) throws
    func check(_ isReady: @autoclosure () -> Bool) -> Bool
    func log(_ message: @autoclosure () throws -> String) rethrows
    func close(_ completion: @escaping () -> Void)
}

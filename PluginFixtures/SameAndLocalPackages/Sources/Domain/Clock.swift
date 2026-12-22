//
//  Clock.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

// An internal protocol: its spy goes in the file with `@testable import Domain`.

// understudy:spy
protocol Clock: Sendable {
    func now() -> Date
}

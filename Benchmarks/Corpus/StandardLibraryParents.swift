//
//  StandardLibraryParents.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// A protocol that inherits `Identifiable` with an identity the spy gives.
@GenerateSpies
protocol Account: Identifiable {
    func balance() -> Int
}

/// One that inherits `Hashable`, and `Equatable` with it.
@GenerateSpies
protocol Badge: Hashable {
    func title() -> String
}

/// One that inherits `Sendable`.
@GenerateSpies
protocol Beacon: Sendable {
    func signal() -> Int
}

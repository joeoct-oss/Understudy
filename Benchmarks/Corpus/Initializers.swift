//
//  Initializers.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// Initializers of every kind a protocol can ask for.
@GenerateSpies
protocol Document {
    init(title: String)
    init(path: String) throws
    init(address: String) async throws
    init?(contents: String)

    func pageCount() -> Int
}

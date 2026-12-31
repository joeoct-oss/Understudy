//
//  AsyncSubscripts.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// The error a shelf throws.
enum ShelfError: Error {
    case missing
}

/// Subscripts and properties whose getters are async, throwing or both.
@GenerateSpies
protocol Shelf {
    var size: Int { get throws }
    var level: Int { get async }

    subscript(position: Int) -> String { get async }

    subscript(title title: String) -> Int { get throws }

    subscript(author author: String) -> [String] { get async throws(ShelfError) }

    subscript(slot slot: Int) -> String { get set }
}

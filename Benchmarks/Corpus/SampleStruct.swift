//
//  SampleStruct.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySamples

/// A struct sampled by its properties, one with a default of its own.
@Sample
struct Product {
    let title: String
    let price: Double
    let stock: Int
    let isNew: Bool
    let tags: [String]
    let ratings: [String: Int]
    let subtitle: String?
    @SampleDefault("Cairo") let city: String
}

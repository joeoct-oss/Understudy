//
//  SampleStructWithInit.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySamples

/// A struct with initializers of its own, one marked for the sample.
@Sample
struct Weight {
    let grams: Int
    let label: String

    init(kilograms: Int) {
        self.init(grams: kilograms * 1_000, label: "kg")
    }

    @SampleInit
    init(grams: Int, label: String) {
        self.grams = grams
        self.label = label
    }
}

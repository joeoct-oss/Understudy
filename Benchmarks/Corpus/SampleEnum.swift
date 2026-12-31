//
//  SampleEnum.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySamples

/// An enum sampled by the case it marks.
@Sample
enum Payment {
    case cash
    @SampleCase case card(number: String, attempts: Int)
    case transfer(String)
}

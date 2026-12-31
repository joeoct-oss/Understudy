//
//  SampleClass.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySamples

/// A class sampled through its initializer.
@Sample
final class Session {
    let user: String
    let attempts: Int

    init(user: String, attempts: Int) {
        self.user = user
        self.attempts = attempts
    }
}

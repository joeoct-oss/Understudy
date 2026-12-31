//
//  ActorProtocol.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// A protocol only an actor conforms to.
@GenerateSpies
protocol Tally: Actor {
    var total: Int { get }

    func add(_ amount: Int)
    func reset() async throws
}

/// A protocol held to the main actor.
@MainActor
@GenerateSpies
protocol Poster {
    var isShown: Bool { get set }

    func show(_ text: String) async
}

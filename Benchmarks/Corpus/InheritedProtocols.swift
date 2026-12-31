//
//  InheritedProtocols.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// A protocol others inherit.
@GenerateSpies
protocol Reading {
    var title: String { get }

    func read(page: Int) -> String
}

/// A child, whose spy answers its parent's requirements too.
@GenerateSpies
protocol Editing: Reading {
    func edit(page: Int, text: String) throws
}

/// A grandchild, whose spy answers those of both.
@GenerateSpies
protocol Publishing: Editing {
    func publish() async throws -> Int
}

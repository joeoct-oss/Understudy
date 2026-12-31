//
//  AssociatedTypes.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// Associated types with constraints on the protocol and on each type.
@GenerateSpies
protocol Feed where Cursor: Hashable {
    associatedtype Post: Equatable
    associatedtype Page: Sequence where Page.Element == Post
    associatedtype Cursor where Cursor: Sendable

    func page(after cursor: Cursor?) -> Page
    func first() async throws -> Post
}

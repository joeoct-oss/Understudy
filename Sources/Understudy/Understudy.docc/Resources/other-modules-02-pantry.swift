//
//  other-modules-02-pantry.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// What the kitchen has in store.
///
/// Requirements:
/// - `Sendable`, because the chef asks for
///   ingredients from other tasks.
public protocol Pantry: Sendable {
    /// How many of the ingredient are left.
    func amount(of ingredient: String) async -> Int
    /// Takes some of the ingredient out.
    func take(_ count: Int, of ingredient: String) async throws
}

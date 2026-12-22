//
//  other-modules-03-chef.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain

/// Cooks with what the pantry has.
public struct Chef {
    private let pantry: any Pantry

    /// Makes a chef who cooks from `pantry`.
    public init(pantry: any Pantry) {
        self.pantry = pantry
    }

    /// Makes an omelette, or says what is missing.
    public func makeOmelette() async throws -> String {
        guard await pantry.amount(of: "egg") >= 3 else {
            return "Not enough eggs"
        }
        try await pantry.take(3, of: "egg")
        return "Omelette"
    }
}

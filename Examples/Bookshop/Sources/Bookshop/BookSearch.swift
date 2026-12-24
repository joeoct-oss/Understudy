//
//  BookSearch.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Finds books by what the reader typed.
///
/// Requirements:
/// - `Sendable`, because the screen searches without blocking the app.
public protocol BookSearch: Sendable {
    /// The books that match the text.
    func books(matching text: String) async throws -> [Book]
}

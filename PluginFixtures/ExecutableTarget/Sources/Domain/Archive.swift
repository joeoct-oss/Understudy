//
//  Archive.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Where exported files go.
public protocol Archive: Sendable {
    /// Keeps `file`.
    func keep(_ file: String)
}

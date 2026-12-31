//
//  LinkOpener.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

// An internal protocol of the app itself. Its spy goes in a file with `@testable import
// SampleApp`.

// understudy:spy
/// Opens links outside the app.
///
/// `Sendable` so an opener can be shared between tasks.
protocol LinkOpener: Sendable {
    /// Opens `link`, and tells whether an app could.
    func open(_ link: URL) async -> Bool
}

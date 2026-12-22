//
//  LinkOpener.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import AppKit

// An internal protocol of the app itself. Its spy goes in a file with `@testable import
// SampleApp`.

// understudy:spy
/// Opens links outside the app.
protocol LinkOpener: Sendable {
    /// Opens `link`, and tells whether an app could.
    func open(_ link: URL) -> Bool
}

/// Opens links in the user's default browser.
struct BrowserLinkOpener: LinkOpener {
    func open(_ link: URL) -> Bool {
        NSWorkspace.shared.open(link)
    }
}

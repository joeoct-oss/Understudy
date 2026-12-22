//
//  BrowserLinkOpener.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import AppKit

/// Opens links in the user's default browser. A `LinkOpener`, so the app can use it.
struct BrowserLinkOpener: LinkOpener {
    func open(_ link: URL) -> Bool {
        NSWorkspace.shared.open(link)
    }
}

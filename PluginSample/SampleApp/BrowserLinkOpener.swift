//
//  BrowserLinkOpener.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// Opens links in the user's default browser. A `LinkOpener`, so the app can use it.
struct BrowserLinkOpener: LinkOpener {
    @MainActor
    func open(_ link: URL) async -> Bool {
        #if os(macOS)
            NSWorkspace.shared.open(link)
        #else
            await UIApplication.shared.open(link)
        #endif
    }
}

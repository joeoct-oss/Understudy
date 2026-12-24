//
//  SampleApp.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Account
import SwiftUI

/// The sample app: it greets the user who signs in.
@main struct SampleApp: App {
    private let signIn: SignIn
    private let linkOpener: BrowserLinkOpener

    var body: some Scene {
        WindowGroup {
            SignInView(signIn: signIn, linkOpener: linkOpener)
        }
    }

    init() {
        linkOpener = BrowserLinkOpener()
        let storage = InMemoryUserStorage()
        signIn = SignIn(storage: storage)
    }
}

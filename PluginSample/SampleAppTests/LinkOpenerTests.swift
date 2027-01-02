//
//  LinkOpenerTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

// LinkOpener is internal to the app. Its spy needs no import here, since the file the plugin
// writes has its own `@testable import SampleApp`. To hand the spy to your app's internal code,
// import the app with `@testable` in the test too.

@Suite struct LinkOpenerTests {
    @Test("An internal protocol of the app gets a spy that answers and records")
    func appProtocolHasASpy() async throws {
        let link = try #require(URL(string: "https://example.com/help"))
        let opener = LinkOpenerSpy()
        opener.openSpy.willReturn(true)
        let openedLinks = [link]

        #expect(await opener.open(link))
        #expect(opener.openSpy.calls == openedLinks)
    }
}

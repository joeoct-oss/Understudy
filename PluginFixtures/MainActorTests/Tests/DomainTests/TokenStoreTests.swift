//
//  TokenStoreTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Testing
import Understudy

@Suite struct TokenStoreTests {
    @Test func nonisolatedSpyWorksFromTheMainActor() async throws {
        let store = TokenStoreSpy(token: "abc")

        try await store.save("def")

        #expect(try await store.token() == "abc")
        #expect(store.saveSpy.callCount == 1)
    }

    @Test func mainActorProtocolKeepsItsActor() {
        let banner = BannerSpy()

        banner.show("Saved")

        #expect(banner.showSpy.callCount == 1)
    }
}

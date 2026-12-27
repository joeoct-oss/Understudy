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
    @Test("A protocol's spy works from a test that runs on the main actor by default")
    func nonisolatedSpyWorksFromTheMainActor() async throws {
        let store = TokenStoreSpy(token: "abc")

        try await store.save("def")

        #expect(try await store.token() == "abc")
        #expect(store.saveSpy.callCount == 1)
    }

    @Test("A main-actor protocol's spy stays on the main actor")
    func mainActorProtocolKeepsItsActor() {
        let banner = BannerSpy()

        banner.show("Saved")

        #expect(banner.showSpy.callCount == 1)
    }

    @Test("A nonisolated type can stand behind a spy's static members")
    nonisolated func staticsReachANonisolatedType() async throws {
        try await FeatureFlagsSpy.withFreshSpies {
            FeatureFlagsSpy.forwardStatics(to: LiveFeatureFlags.self)

            #expect(FeatureFlagsSpy.isOn("search"))
            #expect(FeatureFlagsSpy.isOnSpy.callCount == 1)
        }
    }
}

// Nonisolated, since the module would otherwise make its conformance the main actor's, which
// `forwardStatics(to:)` refuses.
nonisolated private enum LiveFeatureFlags: FeatureFlags {
    static func isOn(_: String) -> Bool {
        true
    }
}

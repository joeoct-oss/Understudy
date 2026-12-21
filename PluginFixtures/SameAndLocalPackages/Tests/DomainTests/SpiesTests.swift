//
//  SpiesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Profiles
import Testing
import Understudy

@Suite struct SpiesTests {
    @Test func greetsAStoredUser() async throws {
        let storage = UserStorageSpy()
        storage.userSpy.willReturn(User(name: "Hassan"))

        let greeting = try await Greeter(storage: storage).greeting(for: "Hassan")

        #expect(greeting == "Hello, Hassan")
        #expect(storage.userSpy.callCount == 1)
    }

    @Test func cacheSpyKeepsItsEntryType() {
        let cache = CacheSpy<Int>()
        cache.entrySpy.willReturn(7)

        #expect(cache.entry(forKey: "answer") == 7)
    }

    @Test func childSpyForwardsToItsParentInTheSameModule() {
        let parent = ClearableSpy()
        let cache = SessionCacheSpy(clearable: parent)

        cache.clear()

        #expect(parent.clearSpy.callCount == 1)
    }

    @Test func childSpyForwardsToItsParentInTheLocalPackage() async throws {
        let parent = ProfileStoreSpy()
        parent.displayNameSpy.willReturn("Hassan")
        let store = AccountStoreSpy(profileStore: parent)

        let name = try await store.displayName(for: 1)

        #expect(name == "Hassan")
    }

    @Test func localPackageProtocolHasASpy() async throws {
        let store = ProfileStoreSpy()
        store.displayNameSpy.willReturn("Hassan")

        #expect(try await store.displayName(for: 1) == "Hassan")
    }
}

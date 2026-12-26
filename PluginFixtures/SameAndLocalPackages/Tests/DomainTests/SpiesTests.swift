//
//  SpiesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Domain_Core
import Profiles
import Testing
import Understudy

@Suite struct SpiesTests {
    @Test("A marked protocol's spy answers and records, like @GenerateSpies")
    func greetsAStoredUser() async throws {
        let storage = UserStorageSpy()
        storage.userSpy.willReturn(User(name: "Hassan"))

        let greeting = try await Greeter(storage: storage).greeting(for: "Hassan")

        #expect(greeting == "Hello, Hassan")
        #expect(storage.userSpy.callCount == 1)
    }

    @Test("A marked protocol's spy passes unscripted calls on to a working fake")
    func spyStandsInFrontOfAWorkingFake() async throws {
        let storage = UserStorageSpy(forwardingTo: MemoryUserStorage())
        try await storage.save(User(name: "Hassan"))

        let greeting = try await Greeter(storage: storage).greeting(for: "Hassan")

        #expect(greeting == "Hello, Hassan")
        #expect(storage.userSpy.callCount == 1)
        #expect(storage.saveSpy.callCount == 1)
    }

    @Test("A protocol with an associated type gets a generic spy")
    func cacheSpyKeepsItsEntryType() {
        let cache = CacheSpy<Int>()
        cache.entrySpy.willReturn(7)

        #expect(cache.entry(forKey: "answer") == 7)
    }

    @Test("A marked protocol's spy records and answers an object of a generic constrained to a class")
    func spyRecordsAnObject() {
        let archive = ArchiveSpy()
        let (old, new) = (Record(), Record())
        archive.putSpy.willReturn(old)

        let given = archive.put(new, replacing: nil)

        #expect(given === old)
        #expect(archive.putSpy.lastCall?.record === new)
        #expect(archive.putSpy.lastCall?.earlier == nil)
    }

    @Test("A marked protocol's spy changes an inout argument, a generic one too")
    func spyChangesAnInoutArgument() {
        let formatter = NameFormatterSpy()
        formatter.formatSpy.willAnswerChanging { name in
            name = name.uppercased()
        }
        formatter.restoreSpy.willAnswerChanging { input in
            input.value = 7
        }
        // `var` because the spies change them.
        var (name, count) = ("Hassan", 1)

        formatter.format(&name)
        formatter.restore(&count, forKey: "count")

        #expect(name == "HASSAN")
        #expect(count == 7)
    }

    @Test("A marked protocol's spy records the value of an autoclosure")
    func spyRecordsAnAutoclosuresValue() {
        let formatter = NameFormatterSpy()

        formatter.note("renamed")

        #expect(formatter.noteSpy.lastCall == "renamed")
    }

    @Test("A marked protocol's streams are fed, with their error written with no any")
    func streamsWithABareErrorAreFed() async throws {
        try await ExchangeSpy.withFreshSpies {
            let exchange = ExchangeSpy()
            let streams = [exchange.trades(), exchange.offers(), ExchangeSpy.bells()]
            let feeds = [exchange.tradesFeeds.last, exchange.offersFeeds.last, ExchangeSpy.bellsFeeds.last]

            for (stream, feed) in zip(streams, feeds) {
                feed?.yield(5)
                feed?.finish()
                let sum = try await stream.reduce(0, +)
                #expect(sum == 5)
            }
        }
    }

    @Test("A child's spy forwards to its parent's spy from the same module")
    func childSpyForwardsToItsParentInTheSameModule() {
        let parent = ClearableSpy()
        let cache = SessionCacheSpy(clearable: parent)

        cache.clear()

        #expect(parent.clearSpy.callCount == 1)
    }

    @Test("A child's spy forwards to its parent's spy from a local package")
    func childSpyForwardsToItsParentInTheLocalPackage() async throws {
        let parent = ProfileStoreSpy()
        parent.displayNameSpy.willReturn("Hassan")
        let store = AccountStoreSpy(profileStore: parent)

        let name = try await store.displayName(for: 1)

        #expect(name == "Hassan")
    }

    @Test("A local package's marked protocol gets a spy")
    func localPackageProtocolHasASpy() async throws {
        let store = ProfileStoreSpy()
        store.displayNameSpy.willReturn("Hassan")

        #expect(try await store.displayName(for: 1) == "Hassan")
    }

    @Test("A target whose module name differs from its name gets a spy that imports the module")
    func moduleNameDiffersFromTargetName() {
        let ledger = LedgerSpy()
        ledger.balanceSpy.willReturn(250)

        #expect(ledger.balance() == 250)
    }
}

/// A storage that works, in memory.
private actor MemoryUserStorage: UserStorage {
    // `var` because `save` adds to it.
    private var users: [String: User]

    init() {
        users = [:]
    }

    func user(named name: String) -> User? {
        users[name]
    }

    func save(_ user: User) {
        users[user.name] = user
    }
}

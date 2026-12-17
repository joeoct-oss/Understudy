//
//  GenericTypedThrowsTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// Swift 6.0 and 6.1 can't declare a protocol requirement that throws its generic parameter
// ("cannot find type 'Failure' in scope"), so these doubles need Swift 6.2 or later.
#if compiler(>=6.2)
    import Testing
    import Understudy

    /// How a generated double of a function that throws its own generic error type behaves once the
    /// compiler builds it: it throws the scripted error as the type the caller chose.
    @Suite("Generated doubles of functions that throw a generic error type")
    struct GenericTypedThrowsTests {
        /// The `StoreError` `body` throws, read through a `do` that catches only that type, so the
        /// test fails to build unless the double throws the caller's type.
        private static func lockReason(_ body: () throws(StoreError) -> Void) -> StoreError? {
            do throws(StoreError) {
                try body()
                return nil
            } catch {
                return error
            }
        }

        /// The `StoreError` an async `body` throws, as ``lockReason(_:)`` reads it.
        private static func asyncLockReason(_ body: () async throws(StoreError) -> Void) async -> StoreError? {
            do throws(StoreError) {
                try await body()
                return nil
            } catch {
                return error
            }
        }

        @Test("A generic typed throw throws the scripted error as the caller's type")
        func genericTypedThrowThrowsTheCallersType() {
            let protocolStore = StoreSpy(load: "profile data")
            let classStore = SpyStore(load: "profile data")
            protocolStore.loadSpy.willThrow(StoreError.locked)
            classStore.loadSpy.willThrow(StoreError.locked)

            let protocolError = Self.lockReason { () throws(StoreError) in
                _ = try protocolStore.load("profile", as: StoreError.self)
            }
            let classError = Self.lockReason { () throws(StoreError) in
                _ = try classStore.load("profile", as: StoreError.self)
            }

            #expect(protocolError == .locked)
            #expect(classError == .locked)
        }

        @Test("A generic typed throw records its arguments, the caller's type included, and answers")
        func genericTypedThrowRecordsAndAnswers() throws {
            let store = StoreSpy(load: "profile data")
            let classStore = SpyStore(load: "settings data")

            let data = try store.load("profile", as: StoreError.self)
            let classData = try classStore.load("settings", as: StoreError.self)

            let call = try #require(store.loadSpy.calls.first)
            let classCall = try #require(classStore.loadSpy.calls.first)
            #expect(data == "profile data")
            #expect(classData == "settings data")
            #expect(call.key == "profile")
            #expect(classCall.key == "settings")
            #expect(ObjectIdentifier(call.failure) == ObjectIdentifier(StoreError.self))
            #expect(ObjectIdentifier(classCall.failure) == ObjectIdentifier(StoreError.self))
        }

        @Test("A caller that chooses Never calls with no try and gets the answer")
        func genericTypedThrowAsNeverNeedsNoTry() {
            let store = StoreSpy(load: "cached")
            let classStore = SpyStore(load: "cached")

            // No `try`: with `Failure` as `Never`, the call throws nothing.
            let data = store.load("profile", as: Never.self)
            let classData = classStore.load("profile", as: Never.self)

            #expect(data == "cached")
            #expect(classData == "cached")
        }

        @Test("A type parameter with no constraint or with several is recorded as its metatype")
        func metatypesOfEveryConstraintAreRecorded() throws {
            let classStore = SpyStore(load: "unused")
            classStore.saveSpy.willThrow(StoreError.locked)

            classStore.describe(Int.self)
            let saveError = Self.lockReason { () throws(StoreError) in
                _ = try classStore.save("draft", as: StoreError.self)
            }

            let described = try #require(classStore.describeSpy.calls.first)
            let saved = try #require(classStore.saveSpy.calls.first)
            #expect(ObjectIdentifier(described) == ObjectIdentifier(Int.self))
            #expect(ObjectIdentifier(saved.failure) == ObjectIdentifier(StoreError.self))
            #expect(saveError == .locked)
        }

        @Test("An actor protocol's generic typed throw is spied through the actor")
        func genericTypedThrowInAnActorSpy() async throws {
            let archive = ArchiveSpy(open: 3)

            let pages = try await archive.open("notes", as: StoreError.self)
            archive.openSpy.willThrow(StoreError.locked)
            let error = await Self.asyncLockReason { () async throws(StoreError) in
                _ = try await archive.open("notes", as: StoreError.self)
            }

            let expectedNames = ["notes", "notes"]
            #expect(pages == 3)
            #expect(error == .locked)
            #expect(archive.openSpy.calls.map(\.name) == expectedNames)
        }
    }

    /// Why a store couldn't answer.
    ///
    /// Conformances:
    /// - `Error`, so a store can throw it as the caller's error type.
    /// - `Equatable`, so a test can check which error came out.
    private enum StoreError: Error, Equatable {
        case locked
    }

    /// Loads values by key, throwing whichever error type the caller asks for.
    @GenerateSpies
    private protocol Store {
        func load<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
    }

    /// A store with more ways to name a type, whose answers and errors the test scripts.
    private protocol DetailedStore {
        func load<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
        func save<Failure: Error & Sendable>(_ value: String, as failure: Failure.Type) throws(Failure)
        func describe<Value>(_ type: Value.Type)
    }

    /// A store whose answers and errors the test scripts.
    ///
    /// Conformances:
    /// - `DetailedStore`, so a test can pass it where a store is expected.
    @GenerateSpies
    private final class SpyStore: DetailedStore {
        @Spied func load<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
        @Spied func save<Failure: Error & Sendable>(_ value: String, as failure: Failure.Type) throws(Failure)
        @Spied func describe<Value>(_ type: Value.Type)
    }

    /// Opens named documents on its own actor, throwing whichever error type the caller asks for.
    ///
    /// Requirements:
    /// - `Actor`, so documents open one at a time and its spy is an actor.
    @GenerateSpies
    private protocol Archive: Actor {
        func open<Failure: Error>(_ name: String, as failure: Failure.Type) throws(Failure) -> Int
    }
#endif

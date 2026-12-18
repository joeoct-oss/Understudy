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

        /// The `StoreFaults.Failure` `body` throws, read through a `do` that catches only that
        /// type.
        private static func sealReason(
            _ body: () throws(StoreFaults.Failure) -> Void
        ) -> StoreFaults.Failure? {
            do throws(StoreFaults.Failure) {
                try body()
                return nil
            } catch {
                return error
            }
        }

        /// The `Failure` detail of the count `body` throws, read through a `do` that catches only
        /// that type.
        private static func refusedCount(
            _ body: () throws(StoreFaults.Count<(Failure: Int, other: Int)>) -> Void
        ) -> Int? {
            do throws(StoreFaults.Count<(Failure: Int, other: Int)>) {
                try body()
                return nil
            } catch {
                return error.detail.Failure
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

        @Test("A type parameter with no constraint, several, or a class one is recorded as its metatype")
        func metatypesOfEveryConstraintAreRecorded() throws {
            let classStore = SpyStore(load: "unused")
            classStore.saveSpy.willThrow(StoreError.locked)

            classStore.describe(Int.self)
            classStore.inspect(Invoice.self)
            let saveError = Self.lockReason { () throws(StoreError) in
                _ = try classStore.save("draft", as: StoreError.self)
            }

            let described = try #require(classStore.describeSpy.calls.first)
            let saved = try #require(classStore.saveSpy.calls.first)
            let inspected = try #require(classStore.inspectSpy.calls.first)
            #expect(ObjectIdentifier(described) == ObjectIdentifier(Int.self))
            #expect(ObjectIdentifier(inspected) == ObjectIdentifier(Invoice.self))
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

        @Test("An actor's @Spied generic typed throw throws the caller's type and records it")
        func genericTypedThrowInAnActorDouble() async throws {
            let archive = SpyArchive(open: 2)
            archive.openSpy.willThrow(StoreError.locked)

            let error = await Self.asyncLockReason { () async throws(StoreError) in
                _ = try await archive.open("notes", as: StoreError.self)
            }

            let call = try #require(archive.openSpy.calls.first)
            #expect(error == .locked)
            #expect(call.name == "notes")
            #expect(ObjectIdentifier(call.failure) == ObjectIdentifier(StoreError.self))
        }

        @Test("A generic parameter named Never or Error is still the caller's error type")
        func genericParameterNamedLikeAStandardTypeIsTheCallersType() {
            let classStore = SpyStore(load: "unused")
            classStore.haltSpy.willThrow(StoreError.locked)
            classStore.resetSpy.willThrow(StoreError.locked)

            let haltError = Self.lockReason { () throws(StoreError) in
                try classStore.halt(as: StoreError.self)
            }
            let resetError = Self.lockReason { () throws(StoreError) in
                try classStore.reset(as: StoreError.self)
            }

            #expect(haltError == .locked)
            #expect(resetError == .locked)
        }

        @Test("A generic error type written in backticks is still the caller's error type")
        func backtickedGenericErrorTypeIsTheCallersType() throws {
            let classStore = SpyStore(load: "unused")
            classStore.peekSpy.willThrow(StoreError.locked)

            let peekError = Self.lockReason { () throws(StoreError) in
                try classStore.peek(as: StoreError.self)
            }

            let call = try #require(classStore.peekSpy.calls.first)
            #expect(peekError == .locked)
            #expect(ObjectIdentifier(call) == ObjectIdentifier(StoreError.self))
        }

        @Test("A generic error type declared in backticks is still the caller's error type")
        func backtickedGenericDeclarationIsTheCallersType() throws {
            let protocolStore = StoreSpy(load: "unused")
            let classStore = SpyStore(load: "unused")
            protocolStore.probeSpy.willThrow(StoreError.locked)
            classStore.probeSpy.willThrow(StoreError.locked)

            let protocolError = Self.lockReason { () throws(StoreError) in
                try protocolStore.probe(as: StoreError.self)
            }
            let classError = Self.lockReason { () throws(StoreError) in
                try classStore.probe(as: StoreError.self)
            }

            let protocolCall = try #require(protocolStore.probeSpy.calls.first)
            let classCall = try #require(classStore.probeSpy.calls.first)
            #expect(protocolError == .locked)
            #expect(classError == .locked)
            #expect(ObjectIdentifier(protocolCall) == ObjectIdentifier(StoreError.self))
            #expect(ObjectIdentifier(classCall) == ObjectIdentifier(StoreError.self))
        }

        @Test("A member type named like a generic parameter is thrown as that member type")
        func memberNamedLikeTheGenericIsThrownAsTheMember() throws {
            let protocolStore = StoreSpy(load: "unused")
            let classStore = SpyStore(load: "unused")
            protocolStore.keepSpy.willThrow(StoreFaults.Failure.sealed)
            classStore.keepSpy.willThrow(StoreFaults.Failure.sealed)

            let protocolFault = Self.sealReason { () throws(StoreFaults.Failure) in
                try protocolStore.keep(4)
            }
            let classFault = Self.sealReason { () throws(StoreFaults.Failure) in
                try classStore.keep("receipt")
            }

            let protocolValue = try #require(protocolStore.keepSpy.calls.first)
            let classValue = try #require(classStore.keepSpy.calls.first)
            #expect(protocolFault == .sealed)
            #expect(classFault == .sealed)
            #expect(protocolValue as? Int == 4)
            #expect(classValue as? String == "receipt")
        }

        @Test("A member or a label named like a generic parameter is not that parameter")
        func memberAndLabelNamedLikeTheGenericAreNotTheGeneric() throws {
            let protocolStore = StoreSpy(load: "unused")
            let classStore = SpyStore(load: "unused")
            let refusal = StoreFaults.Count(detail: (Failure: 3, other: 1))
            protocolStore.tallySpy.willThrow(refusal)
            classStore.tallySpy.willThrow(refusal)

            protocolStore.file("invoice", code: .overdue)
            classStore.file(7, code: .overdue)
            let protocolRefused = Self.refusedCount { () throws(StoreFaults.Count<(Failure: Int, other: Int)>) in
                try protocolStore.tally("receipt")
            }
            let classRefused = Self.refusedCount { () throws(StoreFaults.Count<(Failure: Int, other: Int)>) in
                try classStore.tally(4)
            }

            let protocolFiled = try #require(protocolStore.fileSpy.calls.first)
            let classFiled = try #require(classStore.fileSpy.calls.first)
            #expect(protocolFiled.value as? String == "invoice")
            #expect(protocolFiled.code == .overdue)
            #expect(classFiled.value as? Int == 7)
            #expect(classFiled.code == .overdue)
            #expect(protocolRefused == 3)
            #expect(classRefused == 3)
        }

        @Test("A function that returns one generic parameter and throws another gives both as the caller's types")
        func returnedAndThrownGenericsAreTheCallersTypes() {
            let protocolCodec = CodecSpy(decode: 7)
            let classCodec = SpyCodec(decode: 9)

            let protocolNumber: Int? = try? protocolCodec.decode("count", as: StoreError.self)
            let classNumber: Int? = try? classCodec.decode("count", as: StoreError.self)
            protocolCodec.decodeSpy.willThrow(StoreError.locked)
            classCodec.decodeSpy.willThrow(StoreError.locked)
            let protocolError = Self.lockReason { () throws(StoreError) in
                let _: Int = try protocolCodec.decode("count", as: StoreError.self)
            }
            let classError = Self.lockReason { () throws(StoreError) in
                let _: Int = try classCodec.decode("count", as: StoreError.self)
            }

            #expect(protocolNumber == 7)
            #expect(classNumber == 9)
            #expect(protocolError == .locked)
            #expect(classError == .locked)
        }

        @Test("A static function that throws its generic error type throws the caller's type and records it")
        func staticGenericTypedThrowIsTheCallersType() async throws {
            try await CodecSpy.withFreshSpies {
                try await SpyCodec.withFreshSpies {
                    CodecSpy.lookupSpy.willReturn("shared")
                    SpyCodec.lookupSpy.willThrow(StoreError.locked)

                    let protocolAnswer = try CodecSpy.lookup("theme", as: StoreError.self)
                    let classError = Self.lockReason { () throws(StoreError) in
                        _ = try SpyCodec.lookup("theme", as: StoreError.self)
                    }

                    let protocolCall = try #require(CodecSpy.lookupSpy.calls.first)
                    let classCall = try #require(SpyCodec.lookupSpy.calls.first)
                    #expect(protocolAnswer == "shared")
                    #expect(classError == .locked)
                    #expect(protocolCall.key == "theme")
                    #expect(ObjectIdentifier(protocolCall.failure) == ObjectIdentifier(StoreError.self))
                    #expect(ObjectIdentifier(classCall.failure) == ObjectIdentifier(StoreError.self))
                }
            }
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

    /// Faults a store reports, grouped so one of them can share a generic parameter's name.
    private enum StoreFaults {
        /// Why a store refused to keep a value.
        ///
        /// Conformances:
        /// - `Error`, so a store can throw it.
        /// - `Equatable`, so a test can check which fault came out.
        enum Failure: Error, Equatable {
            case sealed
        }

        /// A code a store files a value under.
        enum Value: Equatable {
            case overdue
        }

        /// How many values a store refused, with details whose labels share a generic's name.
        ///
        /// Conformances:
        /// - `Error`, so a store can throw it.
        struct Count<Detail: Sendable>: Error {
            let detail: Detail
        }
    }

    /// Decodes values by key as the type the caller asks for, throwing the error type it asks for.
    @GenerateSpies
    private protocol Codec {
        static func lookup<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
        func decode<Value, Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> Value
    }

    /// A codec whose answers and errors the test scripts.
    ///
    /// Conformances:
    /// - `Codec`, so a test can pass it where a codec is expected.
    @GenerateSpies
    private final class SpyCodec: Codec {
        @Spied static func lookup<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
        @Spied func decode<Value, Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> Value
    }

    /// Loads values by key, throwing whichever error type the caller asks for.
    @GenerateSpies
    private protocol Store {
        func load<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
        func keep<Failure>(_ value: Failure) throws(StoreFaults.`Failure`)
        func file<Value>(_ value: Value, code: StoreFaults.`Value`)
        func tally<Failure>(_ value: Failure) throws(StoreFaults.Count<(`Failure`: Int, other: Int)>)
        // The backticked declaration is the spelling under test.
        // swiftlint:disable:next generic_type_name
        func probe<`Failure`: Error>(as failure: Failure.Type) throws(Failure)
    }

    /// A store with more ways to name a type, whose answers and errors the test scripts.
    private protocol DetailedStore {
        func load<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
        func save<Failure: Error & Sendable>(_ value: String, as failure: Failure.Type) throws(Failure)
        func describe<Value>(_ type: Value.Type)
        func inspect<Model: Record>(_ type: Model.Type)
        func halt<Never: Swift.Error>(as failure: Never.Type) throws(Never)
        func reset<Error: Swift.Error>(as failure: Error.Type) throws(Error)
        func peek<Failure: Error>(as failure: `Failure`.Type) throws(`Failure`)
        func keep<Failure>(_ value: Failure) throws(StoreFaults.`Failure`)
        func file<Value>(_ value: Value, code: StoreFaults.`Value`)
        func tally<Failure>(_ value: Failure) throws(StoreFaults.Count<(`Failure`: Int, other: Int)>)
        // The backticked declaration is the spelling under test.
        // swiftlint:disable:next generic_type_name
        func probe<`Failure`: Error>(as failure: Failure.Type) throws(Failure)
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
        @Spied func inspect<Model: Record>(_ type: Model.Type)
        @Spied func halt<Never: Swift.Error>(as failure: Never.Type) throws(Never)
        @Spied func reset<Error: Swift.Error>(as failure: Error.Type) throws(Error)
        @Spied func peek<Failure: Error>(as failure: `Failure`.Type) throws(`Failure`)
        @Spied func keep<Failure>(_ value: Failure) throws(StoreFaults.`Failure`)
        @Spied func file<Value>(_ value: Value, code: StoreFaults.`Value`)
        @Spied func tally<Failure>(_ value: Failure) throws(StoreFaults.Count<(`Failure`: Int, other: Int)>)
        // The backticked declaration is the spelling under test.
        // swiftlint:disable:next generic_type_name
        @Spied func probe<`Failure`: Error>(as failure: Failure.Type) throws(Failure)
    }

    /// A record a store keeps, a class that a generic parameter can be constrained to.
    private class Record { }

    /// A kind of record, which a test names as the type a store inspects.
    private final class Invoice: Record { }

    /// An archive whose answers and errors the test scripts, an actor like the real one.
    ///
    /// Conformances:
    /// - `Archive`, so a test can pass it where an archive is expected.
    @GenerateSpies
    private actor SpyArchive: Archive {
        @Spied func open<Failure: Error>(_ name: String, as failure: Failure.Type) throws(Failure) -> Int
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

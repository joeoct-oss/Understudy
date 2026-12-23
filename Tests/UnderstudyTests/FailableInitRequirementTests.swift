//
//  FailableInitRequirementTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How the spy written next to a protocol that declares a failable `init` builds, fails and
/// records. Its spy answers whether the call builds the double: `true`, its first answer, builds
/// it, and `false` makes the `init` give `nil`.
@Suite("Failable init requirements")
struct FailableInitRequirementTests {
    @Test("With no script, init? builds a double with its first answers, and the call is recorded")
    func failableInitBuildsByDefault() async throws {
        try await DocumentSpy.withFreshSpies {
            let document = openDocument(DocumentSpy.self, contents: "notes")

            let expectedContents = ["notes"]
            #expect(DocumentSpy.initSpy.calls == expectedContents)
            #expect(document?.title() == "")
        }
    }

    @Test("willReturn(false) makes the next init? give nil, and the call is still recorded")
    func failableInitGivesNilWhenScripted() async throws {
        try await DocumentSpy.withFreshSpies {
            DocumentSpy.initSpy.willReturn(false)

            let document = openDocument(DocumentSpy.self, contents: "")

            let expectedContents = [""]
            #expect(document == nil)
            #expect(DocumentSpy.initSpy.calls == expectedContents)
        }
    }

    @Test("willReturn(false, for:) makes init? give nil only for that argument")
    func failableInitAnswersByArgument() async throws {
        try await DocumentSpy.withFreshSpies {
            DocumentSpy.initSpy.willReturn(false, for: "")

            let empty = openDocument(DocumentSpy.self, contents: "")
            let full = openDocument(DocumentSpy.self, contents: "notes")

            #expect(empty == nil)
            #expect(full != nil)
            #expect(DocumentSpy.initSpy.callCount == 2)
        }
    }

    @Test("A throwing init? throws, fails or builds as the test scripts it")
    func throwingFailableInitCanThrowFailOrBuild() async throws {
        try await ArchiveSpy.withFreshSpies {
            ArchiveSpy.initPathSpy.willThrow(ArchiveError.locked)
            #expect(throws: ArchiveError.locked) {
                try ArchiveSpy(path: "locked")
            }

            ArchiveSpy.initPathSpy.willReturn(false)
            let missing = try ArchiveSpy(path: "missing")
            ArchiveSpy.initPathSpy.willReturn(true)
            let found = try ArchiveSpy(path: "found")

            #expect(missing == nil)
            #expect(found != nil)

            let expectedPaths = ["locked", "missing", "found"]
            #expect(ArchiveSpy.initPathSpy.calls == expectedPaths)
        }
    }

    @Test("A typed throws init? rethrows the scripted error as its type, or fails")
    func typedThrowsFailableInitThrowsOrFails() async throws {
        try await ArchiveSpy.withFreshSpies {
            ArchiveSpy.initIndexSpy.willThrow(ArchiveError.locked)
            #expect(throws: ArchiveError.locked) {
                try ArchiveSpy(index: 1)
            }

            ArchiveSpy.initIndexSpy.willReturn(false)
            let missing = try ArchiveSpy(index: 2)

            #expect(missing == nil)
        }
    }

    @Test("An async init? can be held, and gives nil when the test answers false")
    func asyncFailableInitCanBeHeld() async throws {
        try await ArchiveSpy.withFreshSpies {
            let held = ArchiveSpy.initRemoteSpy.holdNextCall()
            let task = Task { await ArchiveSpy(remote: "example.com") }

            await held.arrived(within: callWindow)
            held.resume(returning: false)

            #expect(await task.value == nil)
            let expectedRemotes = ["example.com"]
            #expect(ArchiveSpy.initRemoteSpy.calls == expectedRemotes)
        }
    }

    @Test("An async throwing init? can be held and failed, and throws or builds as scripted")
    func asyncThrowingFailableInitFailsThrowsOrBuilds() async throws {
        try await ArchiveSpy.withFreshSpies {
            let held = ArchiveSpy.initMirrorSpy.holdNextCall()
            let task = Task { try await ArchiveSpy(mirror: "held") }

            await held.arrived(within: callWindow)
            held.resume(returning: false)
            let missing = try await task.value

            ArchiveSpy.initMirrorSpy.willThrow(ArchiveError.locked)
            await #expect(throws: ArchiveError.locked) {
                try await ArchiveSpy(mirror: "locked")
            }

            ArchiveSpy.initMirrorSpy.willReturn(true)
            let found = try await ArchiveSpy(mirror: "found")

            #expect(missing == nil)
            #expect(found != nil)
            let expectedMirrors = ["held", "locked", "found"]
            #expect(ArchiveSpy.initMirrorSpy.calls == expectedMirrors)
        }
    }

    @Test("An async typed throws init? can be held and failed, and rethrows its type or builds")
    func asyncTypedThrowsFailableInitFailsThrowsOrBuilds() async throws {
        try await ArchiveSpy.withFreshSpies {
            let held = ArchiveSpy.initShardSpy.holdNextCall()
            let task = Task { try await ArchiveSpy(shard: 1) }

            await held.arrived(within: callWindow)
            held.resume(returning: false)
            let missing = try await task.value

            ArchiveSpy.initShardSpy.willThrow(ArchiveError.locked)
            await #expect(throws: ArchiveError.locked) {
                try await ArchiveSpy(shard: 2)
            }

            ArchiveSpy.initShardSpy.willReturn(true)
            let found = try await ArchiveSpy(shard: 3)

            #expect(missing == nil)
            #expect(found != nil)
            let expectedShards = [1, 2, 3]
            #expect(ArchiveSpy.initShardSpy.calls == expectedShards)
        }
    }

    @Test("init! is spied the same way as init?")
    func implicitlyUnwrappedInitIsFailable() async throws {
        try await TicketSpy.withFreshSpies {
            TicketSpy.initSpy.willReturnNext(true, then: false)

            let built: TicketSpy? = TicketSpy(code: "A1")
            let failed: TicketSpy? = TicketSpy(code: "B2")

            #expect(built != nil)
            #expect(failed == nil)
            #expect(TicketSpy.initSpy.callCount == 2)
        }
    }

    @Test("An actor's init? and a main actor's init? fail and record")
    func actorAndMainActorFailableInits() async throws {
        try await VaultSpy.withFreshSpies {
            try await PosterSpy.withFreshSpies {
                VaultSpy.initSpy.willReturn(false)
                PosterSpy.initSpy.willReturn(false)

                let vault = VaultSpy(owner: "ana")
                let poster = await PosterSpy(text: "hi")

                #expect(vault == nil)
                #expect(poster == nil)
                #expect(VaultSpy.initSpy.callCount == 1)
                #expect(PosterSpy.initSpy.callCount == 1)
            }
        }
    }

    @Test("A nonisolated init? with no global actor fails when scripted and records the call")
    func nonisolatedFailableInit() async throws {
        try await ReceiptSpy.withFreshSpies {
            ReceiptSpy.initSpy.willReturn(false, for: 0)

            let empty = ReceiptSpy(amount: 0)
            let paid = ReceiptSpy(amount: 12)

            let expectedAmounts = [0, 12]
            #expect(empty == nil)
            #expect(paid?.total() == 0)
            #expect(ReceiptSpy.initSpy.calls == expectedAmounts)
        }
    }

    @Test("Parallel tests each see only their own init? script and calls", arguments: 0..<8)
    func failableInitKeptPerTest(_ number: Int) async throws {
        try await DocumentSpy.withFreshSpies {
            let fails = number.isMultiple(of: 2)
            DocumentSpy.initSpy.willReturn(!fails)

            let document = openDocument(DocumentSpy.self, contents: "file \(number)")

            let expectedContents = ["file \(number)"]
            #expect((document == nil) == fails)
            #expect(DocumentSpy.initSpy.calls == expectedContents)
        }
    }
}

/// Opens a document the way production code would, through the protocol.
private func openDocument<Opened: Document>(_ type: Opened.Type, contents: String) -> Opened? {
    Opened(contents: contents)
}

/// A document that may not open from its contents.
@GenerateSpies
private protocol Document {
    init?(contents: String)

    func title() -> String
}

/// Why an archive didn't open.
///
/// Conformances:
/// - `Error`, so the typed throws init can name it and its spy can throw it.
private enum ArchiveError: Error {
    case locked
}

/// An archive opened by a throwing, a typed throws, an async, an async throwing or an async
/// typed throws failable init.
///
/// Requirements:
/// - `Sendable`, so its async init's spy can be held.
@GenerateSpies
private protocol Archive: Sendable {
    init?(path: String) throws
    init?(index: Int) throws(ArchiveError)
    init?(remote: String) async
    init?(mirror: String) async throws
    init?(shard: Int) async throws(ArchiveError)

    func size() -> Int
}

/// A ticket made with an implicitly unwrapped failable init.
@GenerateSpies
private protocol Ticket {
    init!(code: String)
}

/// A vault kept by an actor, which may not open for its owner.
///
/// Requirements:
/// - `Actor`, so the tests check an actor spy's failable init, which delegates without
///   `convenience`.
@GenerateSpies
private protocol Vault: Actor {
    init?(owner: String)

    func total() -> Int
}

/// A poster shown on the main actor, which may not be made from its text.
@MainActor
@GenerateSpies
private protocol Poster {
    init?(text: String)

    func isShown() -> Bool
}

/// A receipt that may not be made for its amount, with a `nonisolated` init and no global actor.
@GenerateSpies
private protocol Receipt {
    nonisolated init?(amount: Int)

    func total() -> Int
}

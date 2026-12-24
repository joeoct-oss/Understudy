//
//  EffectfulSubscriptTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Subscripts whose `get` throws or is async: their get spy is scripted, held and checked like the
/// spy of a function with the same effects.
@Suite("Subscripts with effects")
struct EffectfulSubscriptTests {
    /// The error `vault[3]` throws, typed as the subscript declares it.
    private static func lockReason(in vault: some Vault) -> VaultError? {
        do throws(VaultError) {
            _ = try vault[3]
            return nil
        } catch {
            return error
        }
    }

    /// The error `archive[month: 3]` throws, typed as the subscript declares it.
    private static func monthLockReason(in archive: some Archive) async -> VaultError? {
        do throws(VaultError) {
            _ = try await archive[month: 3]
            return nil
        } catch {
            return error
        }
    }

    #if compiler(>=6.4)
        /// A catalog that answers `price` for every name, and 3, 1 and 2 for its other plain
        /// subscripts.
        private static func catalog(pricedAt price: Int) -> SpyCatalog {
            SpyCatalog(subscriptName: price, subscriptRowColumn: 3, subscriptFlag: 1, subscriptLevel: 2)
        }
    #endif

    @Test("A throwing subscript throws the error the test scripts, and still records the call")
    func throwingSubscriptThrowsTheScriptedError() throws {
        let settings = SettingsSpy()
        settings.subscriptKeySpy.willReturn("dark")
        settings.subscriptRowColumnSpy.willThrow(SettingsError.unavailable)

        let theme = try settings["theme"]
        settings.subscriptKeySpy.willThrow(SettingsError.unavailable)

        #expect(theme == "dark")
        #expect(throws: SettingsError.unavailable) {
            try settings["language"]
        }
        #expect(throws: SettingsError.unavailable) {
            try settings[1, 2]
        }
        settings.subscriptKeySpy.expect("theme")
        settings.subscriptKeySpy.expect("language")
        settings.subscriptKeySpy.verify()
        #expect(settings.subscriptRowColumnSpy.lastCall?.column == 2)
    }

    @Test("A subscript whose get throws(Never) is read with no try, and answers what the test scripts")
    func neverThrowingSubscriptNeedsNoTry() {
        let settings = SettingsSpy()
        settings.subscriptFlagSpy.willReturn(5)

        // No `try`: a get that throws `Never` throws nothing, so its spy is a plain `Spy`.
        let value = settings[true]

        let expectedFlags = [true]
        #expect(value == 5)
        #expect(settings.subscriptFlagSpy.calls == expectedFlags)
    }

    @Test("A subscript whose get throws(Swift.Never) is read with no try, like throws(Never)")
    func qualifiedNeverThrowingSubscriptNeedsNoTry() {
        let settings = SettingsSpy()
        settings.subscriptLevelSpy.willReturn(8)

        // No `try`: `Swift.Never` is `Never` spelled in full, so this spy is a plain `Spy` too.
        let value = settings[0.5]

        let expectedLevels = [0.5]
        #expect(value == 8)
        #expect(settings.subscriptLevelSpy.calls == expectedLevels)
    }

    @Test("A subscript with a typed throws rethrows the spy's error as its type")
    func typedThrowingSubscriptRethrowsItsType() {
        let vault = VaultSpy(subscript: "key")
        vault.subscriptSpy.willThrow(VaultError.locked)

        // `lockReason(in:)` compiles only because the subscript throws `VaultError`, not
        // `any Error`.
        let caught = Self.lockReason(in: vault)

        let expectedSlots = [3]
        #expect(caught == .locked)
        #expect(vault.subscriptSpy.calls == expectedSlots)
    }

    @Test("The spy of a protocol that inherits one with a throwing subscript forwards its gets")
    func inheritedThrowingSubscriptForwards() {
        let vault = SafeSpy(vault: VaultSpy(subscript: "key"))
        vault.subscriptSpy.willThrow(VaultError.locked)

        let caught = Self.lockReason(in: vault)

        let expectedSlots = [3]
        #expect(caught == .locked)
        #expect(vault.vaultSpy.subscriptSpy.calls == expectedSlots)
    }

    @Test("An async subscript's get can be held until the test resumes it")
    func asyncSubscriptCanBeHeld() async {
        let inbox = InboxSpy(subscript: 0)
        let held = inbox.subscriptSpy.holdNextCall()

        let task = Task {
            await inbox["drafts"]
        }
        let folder = await held.arrived(within: callWindow)
        held.resume(returning: 4)
        let count = await task.value

        #expect(folder == "drafts")
        #expect(count == 4)
    }

    @Test("An async subscript with no index answers what the test scripts")
    func asyncSubscriptWithNoIndexAnswers() async {
        let counter = CounterSpy(subscript: 2)

        let count = await counter[]

        #expect(count == 2)
        #expect(counter.subscriptSpy.callCount == 1)
    }

    @Test("A subscript with no index and no effects answers what the test scripts")
    func subscriptWithNoIndexAnswers() {
        let scoreboard = ScoreboardSpy(subscript: 5)

        let count = scoreboard[]

        #expect(count == 5)
        #expect(scoreboard.subscriptSpy.callCount == 1)
    }

    @Test("An async throwing subscript answers, then throws what the test scripts")
    func asyncThrowingSubscriptAnswersAndThrows() async throws {
        let archive = ArchiveSpy(subscriptYear: "2025")
        archive.subscriptMonthSpy.willThrow(VaultError.locked)

        let first = try await archive[2025]
        archive.subscriptYearSpy.willThrow(SettingsError.unavailable)
        let monthError = await Self.monthLockReason(in: archive)

        let expectedYears = [2025, 2026]
        await #expect(throws: SettingsError.unavailable) {
            try await archive[2026]
        }
        #expect(first == "2025")
        #expect(monthError == .locked)
        #expect(archive.subscriptYearSpy.calls == expectedYears)
    }

    @Test("An actor protocol's async throwing subscript is spied through the actor")
    func actorSubscriptWithEffects() async throws {
        let shelf = ShelfSpy(subscript: "book")
        let held = shelf.subscriptSpy.holdNextCall()

        let task = Task {
            try await shelf[1]
        }
        let slot = await held.arrived(within: callWindow)
        held.resume(throwing: SettingsError.unavailable)
        let result = await task.result

        #expect(slot == 1)
        #expect(throws: SettingsError.unavailable) {
            try result.get()
        }
    }

    @Test("A main actor protocol's async subscript is read on the main actor")
    @MainActor
    func mainActorSubscriptIsAwaited() async {
        let board = BoardSpy(subscript: "note")

        let pinned = await board[7]

        let expectedPins = [7]
        #expect(pinned == "note")
        #expect(board.subscriptSpy.calls == expectedPins)
    }

    // Swift 6.4 is the first to expand a body macro on a subscript's `get`.
    #if compiler(>=6.4)
        @Test("A class's @Spied get that throws gets the same throwing spy")
        func classSubscriptWithEffects() throws {
            let catalog = Self.catalog(pricedAt: 10)
            let caught = Self.catalog(pricedAt: 0)
            caught.subscriptNameSpy.willThrow(SettingsError.unavailable)
            catalog.subscriptCodeSpy.willThrow(LookupError.unknownCode)

            let price = try catalog["book"]
            let lookup = Result { () throws(LookupError) in try catalog[7] }

            let expectedNames = ["book"]
            let expectedThrownNames = ["pen"]
            #expect(price == 10)
            #expect(catalog.subscriptNameSpy.calls == expectedNames)
            #expect(throws: SettingsError.unavailable) {
                try caught["pen"]
            }
            #expect(caught.subscriptNameSpy.calls == expectedThrownNames)
            #expect(lookup == .failure(.unknownCode))
        }

        @Test("A class's @Spied get keeps throws(any Error), throws(Never) and throws(Swift.Never) as written")
        func classSubscriptWithSpelledOutErrors() throws {
            let catalog = Self.catalog(pricedAt: 10)
            catalog.subscriptRowColumnSpy.willThrow(SettingsError.unavailable)

            // No `try`: a get that throws `Never`, written either way, gets a plain `Spy`.
            let flagged = catalog[true]
            let levelled = catalog[0.5]

            let expectedFlags = [true]
            let expectedLevels = [0.5]
            #expect(flagged == 1)
            #expect(levelled == 2)
            #expect(catalog.subscriptFlagSpy.calls == expectedFlags)
            #expect(catalog.subscriptLevelSpy.calls == expectedLevels)
            #expect(throws: SettingsError.unavailable) {
                try catalog[3, 4]
            }
            #expect(catalog.subscriptRowColumnSpy.lastCall?.column == 4)
        }

        @Test("A class's and an actor's async @Spied get await the spy, which a test can hold")
        func classAndActorAsyncSubscripts() async throws {
            let mailbox = SpyMailbox(subscript: 1)
            let rack = SpyRack(subscript: "coat")
            let held = mailbox.subscriptSpy.holdNextCall()

            let task = Task {
                try await mailbox["inbox"]
            }
            let folder = await held.arrived(within: callWindow)
            held.resume(returning: 9)
            let count = try await task.value
            let item = await rack[2]

            let expectedHooks = [2]
            #expect(folder == "inbox")
            #expect(count == 9)
            #expect(item == "coat")
            #expect(rack.subscriptSpy.calls == expectedHooks)
        }

        @Test("An actor's nonisolated and main actor async @Spied gets keep their isolation")
        func isolatedAsyncSubscripts() async {
            let locker = SpyLocker(subscriptCode: true, subscriptSlot: "coats")

            let opens = await locker[7]
            let label = await locker["top"]

            let expectedCodes = [7]
            let expectedSlots = ["top"]
            #expect(opens)
            #expect(label == "coats")
            #expect(locker.subscriptCodeSpy.calls == expectedCodes)
            #expect(locker.subscriptSlotSpy.calls == expectedSlots)
        }
    #endif
}

/// The error a settings store throws when it can't be read.
///
/// Conformances:
/// - `Error`, so a spy can throw it.
/// - `Equatable`, so a test can check which error came out.
private enum SettingsError: Error, Equatable {
    case unavailable
}

/// Settings read by key or by position, which may fail.
@GenerateSpies
private protocol Settings: AnyObject {
    subscript(key: String) -> String? { get throws }

    subscript(row: Int, column: Int) -> Int { get throws(any Error) }

    subscript(flag: Bool) -> Int { get throws(Never) }

    subscript(level: Double) -> Int { get throws(Swift.Never) }
}

/// The error a vault throws, named by its subscript.
///
/// Conformances:
/// - `Error`, so a spy can throw it.
/// - `Equatable`, so a test can check which error came out.
private enum VaultError: Error, Equatable {
    case locked
}

/// A vault whose slots throw only `VaultError`.
@GenerateSpies
private protocol Vault: AnyObject {
    subscript(slot: Int) -> String { get throws(VaultError) }
}

/// A vault in a safe, which the safe's spy reaches through the vault's spy.
@GenerateSpies
private protocol Safe: Vault {
    func open()
}

/// An inbox whose folder counts load from a server.
///
/// Requirements:
/// - `Sendable`, so a task can read it while the test holds the read.
@GenerateSpies
private protocol Inbox: Sendable {
    subscript(folder: String) -> Int { get async }
}

/// A counter read with no index.
///
/// Requirements:
/// - `Sendable`, so its spy can be read from any task.
@GenerateSpies
private protocol Counter: Sendable {
    subscript() -> Int { get async }
}

/// A scoreboard read with no index and no effects.
///
/// Requirements:
/// - none: the spy is read on the test's own task.
@GenerateSpies
private protocol Scoreboard {
    subscript() -> Int { get }
}

/// An archive of entries read by year, which may fail, and by month, which fails only with a
/// `VaultError`.
@GenerateSpies
private protocol Archive: AnyObject {
    subscript(year: Int) -> String { get async throws }

    subscript(month month: Int) -> String? { get async throws(VaultError) }
}

/// A shelf on its own actor, whose slots load and may fail.
///
/// Requirements:
/// - `Actor`, so its reads run one at a time and its spy is an actor.
@GenerateSpies
private protocol Shelf: Actor {
    subscript(slot: Int) -> String { get async throws }
}

/// A board of notes pinned by number, owned by the main actor.
@MainActor
@GenerateSpies
private protocol Board {
    subscript(pin: Int) -> String { get async }
}

/// The error a catalog throws for a code it doesn't know.
///
/// Conformances:
/// - `Error`, so a spy can throw it.
/// - `Equatable`, so a test can compare the failed result.
private enum LookupError: Error, Equatable {
    case unknownCode
}

#if compiler(>=6.4)
    /// A catalog of prices read by name, and of names read by code, which may fail.
    private protocol Catalog: AnyObject {
        subscript(name: String) -> Int { get throws }

        subscript(code: Int) -> String? { get throws(LookupError) }

        subscript(row: Int, column: Int) -> Int { get throws(any Error) }

        subscript(flag: Bool) -> Int { get throws(Never) }

        subscript(level: Double) -> Int { get throws(Swift.Never) }
    }

    /// A catalog whose prices the test scripts.
    ///
    /// Conformances:
    /// - `Catalog`, so a test can pass it where a catalog is expected.
    @GenerateSpies
    private final class SpyCatalog: Catalog {
        subscript(name: String) -> Int {
            @Spied get throws { }
        }

        subscript(code: Int) -> String? {
            @Spied get throws(LookupError) { }
        }

        subscript(row: Int, column: Int) -> Int {
            @Spied get throws(any Error) { }
        }

        subscript(flag: Bool) -> Int {
            @Spied get throws(Never) { }
        }

        subscript(level: Double) -> Int {
            @Spied get throws(Swift.Never) { }
        }
    }

    /// A mailbox whose folder counts load from a server and may fail.
    ///
    /// Requirements:
    /// - `Sendable`, so a task can read it while the test holds the read.
    private protocol Mailbox: Sendable {
        subscript(folder: String) -> Int { get async throws }
    }

    /// A mailbox whose counts the test scripts and holds.
    ///
    /// Conformances:
    /// - `Mailbox`, so a test can pass it where a mailbox is expected.
    @GenerateSpies
    private final class SpyMailbox: Mailbox {
        subscript(folder: String) -> Int {
            @Spied get async throws { }
        }
    }

    /// A coat rack on its own actor, read by hook.
    ///
    /// Requirements:
    /// - `Actor`, so its reads run one at a time.
    private protocol Rack: Actor {
        subscript(hook: Int) -> String { get async }
    }

    /// A rack whose hooks the test scripts.
    ///
    /// Conformances:
    /// - `Rack`, so a test can pass it where a rack is expected.
    @GenerateSpies
    private actor SpyRack: Rack {
        subscript(hook: Int) -> String {
            @Spied get async { }
        }
    }

    /// A locker on its own actor whose codes are checked off the actor, and whose labels are read
    /// on the main actor.
    ///
    /// Conformances:
    /// - none: the test reads the actor's own subscripts.
    @GenerateSpies
    private actor SpyLocker {
        nonisolated subscript(code: Int) -> Bool {
            @Spied get async { }
        }

        @MainActor subscript(slot: String) -> String {
            @Spied get async { }
        }
    }
#endif

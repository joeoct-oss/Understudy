//
//  EffectfulSubscriptTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Subscripts whose `get` throws: their get spy is a `ThrowingSpy`, scripted and checked like a
/// throwing function's.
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
#endif

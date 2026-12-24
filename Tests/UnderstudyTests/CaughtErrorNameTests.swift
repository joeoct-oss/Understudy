//
//  CaughtErrorNameTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves when its typed throw names `understudyCaughtError`, the name a
/// spy gives the error it catches, as a member or a tuple label rather than as the type itself.
@Suite("Generated doubles whose typed throw names the caught error as a member or a label")
struct CaughtErrorNameTests {
    /// The `MeterFaults.understudyCaughtError` `body` throws, read through a `do` that catches only
    /// that type, so the test fails to build unless the double throws it.
    private static func auditFault(
        _ body: () throws(MeterFaults.understudyCaughtError) -> Void
    ) -> MeterFaults.understudyCaughtError? {
        do throws(MeterFaults.understudyCaughtError) {
            try body()
            return nil
        } catch {
            return error
        }
    }

    /// The count of the `MeterTally` `body` throws, read through a `do` that catches only that
    /// type.
    private static func tallyCount(_ body: () throws(MeterTally) -> Void) -> Int? {
        do throws(MeterTally) {
            try body()
            return nil
        } catch {
            return error.count
        }
    }

    @Test("A member named like the caught error is thrown as that member type")
    func memberNamedLikeTheCaughtErrorIsThrown() {
        let protocolMeter = MeterSpy()
        let classMeter = SpyMeter()
        protocolMeter.auditSpy.willThrow(MeterFaults.understudyCaughtError.unreadable)
        classMeter.auditSpy.willThrow(MeterFaults.understudyCaughtError.unreadable)

        let protocolFault = Self.auditFault { () throws(MeterFaults.understudyCaughtError) in
            try protocolMeter.audit()
        }
        let classFault = Self.auditFault { () throws(MeterFaults.understudyCaughtError) in
            try classMeter.audit()
        }

        #expect(protocolFault == .unreadable)
        #expect(classFault == .unreadable)
        #expect(protocolMeter.auditSpy.callCount == 1)
        #expect(classMeter.auditSpy.callCount == 1)
    }

    @Test("A tuple label or a parameter named like the caught error is thrown as written")
    func labelNamedLikeTheCaughtErrorIsThrown() {
        let protocolMeter = MeterSpy()
        let classMeter = SpyMeter()
        protocolMeter.sumSpy.willThrow(MeterTally(count: 3))
        classMeter.sumSpy.willThrow(MeterTally(count: 5))

        let protocolCount = Self.tallyCount { () throws(MeterTally) in
            try protocolMeter.sum()
        }
        let classCount = Self.tallyCount { () throws(MeterTally) in
            try classMeter.sum()
        }

        #expect(protocolCount == 3)
        #expect(classCount == 5)
        #expect(protocolMeter.sumSpy.callCount == 1)
        #expect(classMeter.sumSpy.callCount == 1)
    }
}

/// Faults a meter reports, one of them named like the error a spy catches.
private enum MeterFaults {
    // Why a meter couldn't be audited. It conforms to `Error`, so a meter can throw it, and to
    // `Equatable`, so a test can check which fault came out. Its lowercase name is the spelling
    // under test: a spy names the error it catches `understudyCaughtError`.
    // swift-format-ignore: TypeNamesShouldBeCapitalized
    // swiftlint:disable:next type_name - the lowercase name is the spelling under test
    enum understudyCaughtError: Error, Equatable {
        case unreadable
    }
}

/// How many readings a meter counted, typed by details whose labels share the caught error's name.
///
/// Conformances:
/// - `Error`, so a meter can throw it.
private struct Readings<Detail>: Error {
    let count: Int
}

/// The tally a meter throws, its detail labelled with the caught error's name.
private typealias MeterTally = Readings<(understudyCaughtError: Int, (_ understudyCaughtError: Int) -> Void)>

/// Reads a meter, throwing faults whose types name the caught error as a member or a label.
@GenerateSpies
private protocol Meter {
    func audit() throws(MeterFaults.understudyCaughtError)
    func sum() throws(Readings<(understudyCaughtError: Int, (_ understudyCaughtError: Int) -> Void)>)
}

/// A meter whose errors the test scripts.
///
/// Conformances:
/// - `Meter`, so a test can pass it where a meter is expected.
@GenerateSpies
private final class SpyMeter: Meter {
    @Spied func audit() throws(MeterFaults.understudyCaughtError)
    @Spied func sum() throws(Readings<(understudyCaughtError: Int, (_ understudyCaughtError: Int) -> Void)>)
}

//
//  DoublePropertiesAndSubscriptsGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Double properties and subscripts" article, as the article shows them.
@Suite("Guide: double properties and subscripts")
struct DoublePropertiesAndSubscriptsGuide {
    @Test("A spied property records its sets and answers what the test scripts")
    func spiedPropertyRecordsItsSets() {
        let session = SpySession(user: "ana")
        session.token = "abc"

        let expectedTokens = ["abc"]
        #expect(session.tokenSpy.sets == expectedTokens)
        // how many times `user` was read
        #expect(session.userSpy.getCount == 0)
        session.userSpy.willReturn("bo")

        #expect(session.user == "bo")
        #expect(session.theme == "light")
    }

    @Test("A recorded property in a double written by hand records its sets")
    func recordedPropertyRecordsItsSets() {
        let session = HandWrittenSession()

        session.user = "bo"

        let expectedUsers = ["bo"]
        #expect(session.$user.sets == expectedUsers)
    }

    @Test("A subscript whose get throws throws what the test scripts and records the get")
    func throwingSubscriptThrowsWhatTheTestScripts() {
        let preferences = PreferencesSpy()
        preferences.subscriptSpy.willThrow(PreferencesError.unavailable)

        #expect(throws: PreferencesError.unavailable) {
            try preferences["theme"]
        }
        preferences.subscriptSpy.expect("theme")
        preferences.subscriptSpy.verify()
    }

    @Test("An async subscript's get can be held until the test resumes it")
    func asyncSubscriptGetCanBeHeld() async {
        let outbox = OutboxSpy(subscript: 0)
        let held = outbox.subscriptSpy.holdNextCall()

        let count = Task {
            await outbox["drafts"]
        }
        #expect(await held.arrived() == "drafts")
        held.resume(returning: 4)
        #expect(await count.value == 4)
    }

    #if compiler(>=6.4)
        @Test("A subscript's gets and sets go to their own spies")
        func subscriptGetsAndSetsGoToTheirOwnSpies() {
            let list = SpyList(subscript: .apple)
            list.subscriptSpy.willReturn(.pear)
            list[2] = .plum

            // the index of every get
            let expectedGets = [0]
            let expectedSets = [2]
            #expect(list[0] == .pear)
            #expect(list.subscriptSpy.calls == expectedGets)
            let setIndexes = list.subscriptSetSpy.calls.map(\.index)
            #expect(setIndexes == expectedSets)
        }
    #endif
}

/// A signed in session.
///
/// Requirements:
/// - `AnyObject`, so the code under test sets its properties through a shared reference.
private protocol Session: AnyObject {
    var user: String { get set }
    var token: String? { get set }
    var theme: String { get set }
}

/// The session the property examples read.
///
/// Conformances:
/// - `Session`, so it stands in for the real session.
@GenerateSpies
private final class SpySession: Session {
    // `var` because the code under test
    // signs a different user in.
    @SpiedProperty var user: String
    // `var` because the code under test sets
    // the token after signing in.
    @SpiedProperty var token: String?
    // `var` because the code under test
    // changes the theme.
    // starts as "light"; the init doesn't ask
    @SpiedProperty var theme: String = "light"
}

/// A session written by hand, with a recorded property.
///
/// Conformances:
/// - `Session`, so it stands in for the real session.
private final class HandWrittenSession: Session {
    // `var` because the code under test
    // signs a different user in.
    @Recorded var user = "ana"
    // `var` because the protocol asks for a settable token.
    var token: String?
    // `var` because the protocol asks for a settable theme.
    var theme: String

    init() {
        theme = "light"
    }
}

/// An item on a list.
///
/// Conformances:
/// - `Equatable`, so a test can compare the item a get answers.
/// - `Sendable`, so a spy can keep it as an answer.
private enum Item: Equatable, Sendable {
    case apple
    case pear
    case plum
}

/// A list of items, read and written by index.
///
/// Requirements:
/// - `AnyObject`, so a set through the subscript reaches the one list every reader sees.
private protocol ItemList: AnyObject {
    subscript(index: Int) -> Item { get set }
}

/// The error reading a preference throws.
///
/// Conformances:
/// - `Error`, so a spy can throw it.
/// - `Equatable`, so a test can check which error came out.
private enum PreferencesError: Error, Equatable {
    case unavailable
}

/// Preferences read by key, which may fail.
///
/// Requirements:
/// - `AnyObject`, so every reader shares one store.
@GenerateSpies
private protocol Preferences: AnyObject {
    subscript(key: String) -> String? { get throws }
}

/// An outbox whose folder counts load from a server.
///
/// Requirements:
/// - `Sendable`, so a task can read it while the test holds the read.
@GenerateSpies
private protocol Outbox: Sendable {
    subscript(folder: String) -> Int { get async }
}

#if compiler(>=6.4)
    // The macro writes the get and the set, so the empty set has no use for its new value yet.
    // swiftlint:disable unused_setter_value
    /// The list the subscript example reads.
    ///
    /// Conformances:
    /// - `ItemList`, so it stands in for the real list.
    @GenerateSpies
    private final class SpyList: ItemList {
        subscript(index: Int) -> Item {
            @Spied get { }
            @Spied set { }
        }
    }
#endif
// swiftlint:enable unused_setter_value

//
//  PropertySpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// A property spy answers gets, counts them, and keeps every set, as a real property would.
@Suite("Property spy")
struct PropertySpyTests {
    @Test("Gets answer the scripted value and are counted")
    func getsAnswerTheScriptedValueAndAreCounted() {
        let token = PropertySpy<String?>(returning: "abc")

        let first = token.get()
        let second = token.get()

        #expect(first == "abc")
        #expect(second == "abc")
        #expect(token.getCount == 2)
        #expect(token.sets.isEmpty)
    }

    @Test("Sets are kept in order and change what later gets answer")
    func setsAreKeptAndChangeWhatLaterGetsAnswer() {
        let token = PropertySpy<String?>(returning: nil)

        token.set("one")
        token.set(nil)
        token.set("two")
        let read = token.get()

        let expected: [String?] = ["one", nil, "two"]
        #expect(token.sets == expected)
        #expect(read == "two")
        #expect(token.value == "two")
    }

    @Test("willReturn changes the answer without counting as a set")
    func willReturnChangesTheAnswerWithoutCountingAsASet() {
        let count = PropertySpy<Int>(returning: 0)

        count.willReturn(5)

        #expect(count.get() == 5)
        #expect(count.sets.isEmpty)
    }

    @Test("A set on a spy that forwards gives it a value of its own, for a fake whose property can't be set")
    func setOnAForwardingSpy() {
        let title = PropertySpy<String>.forwarding()

        title.set("Notes")

        let expected = ["Notes"]
        #expect(title.sets == expected)
        #expect(title.scriptedValue() == "Notes")
    }
}

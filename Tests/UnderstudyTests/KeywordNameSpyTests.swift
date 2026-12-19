//
//  KeywordNameSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves once the compiler builds it when a requirement's name is written
/// in backticks: its spy drops the backticks from its name, and a name in backticks overloads the
/// same name without them.
@Suite("Generated doubles of names in backticks")
struct KeywordNameSpyTests {
    @Test("A spy of a keyword name in backticks is named without them and records calls")
    func keywordNameSpyRecordsCalls() {
        let protocolLedger = LedgerSpy()
        let classLedger = SpyLedger()

        protocolLedger.repeat(2)
        classLedger.repeat(3)

        let expectedProtocolCounts = [2]
        let expectedClassCounts = [3]
        #expect(protocolLedger.repeatSpy.calls == expectedProtocolCounts)
        #expect(classLedger.repeatSpy.calls == expectedClassCounts)
    }

    @Test("A spy of a keyword name in backticks takes its answer under that name")
    func keywordNameSpyTakesItsAnswer() {
        let protocolLedger = LedgerSpy(return: 4)
        let classLedger = SpyLedger(return: 7)

        #expect(protocolLedger.return() == 4)
        #expect(classLedger.return() == 7)
        #expect(protocolLedger.returnSpy.callCount == 1)
        #expect(classLedger.returnSpy.callCount == 1)
    }

    @Test("A name in backticks and the same name without them are overloads, each with its own spy")
    func backtickedNameOverloadsTheSameName() {
        let protocolLedger = LedgerSpy()
        let classLedger = SpyLedger()

        protocolLedger.post(first: "rent")
        protocolLedger.post(second: "food")
        classLedger.post(first: "fuel")

        let expectedFirst = ["rent"]
        let expectedSecond = ["food"]
        let expectedClassFirst = ["fuel"]
        #expect(protocolLedger.postFirstSpy.calls == expectedFirst)
        #expect(protocolLedger.postSecondSpy.calls == expectedSecond)
        #expect(classLedger.postFirstSpy.calls == expectedClassFirst)
        #expect(classLedger.postSecondSpy.callCount == 0)
    }
}

/// Keeps a ledger whose entries a test checks.
@GenerateSpies
private protocol Ledger {
    func `repeat`(_ count: Int)
    func `return`() -> Int
    func post(first entry: String)
    // A name in backticks that needs none is this test's subject.
    func `post`(second entry: String)
}

/// A ledger whose answers the test scripts.
///
/// Conformances:
/// - `Ledger`, so a test can pass it where a ledger is expected.
@GenerateSpies
private final class SpyLedger: Ledger {
    @Spied func `repeat`(_ count: Int)
    @Spied func `return`() -> Int
    @Spied func post(first entry: String)
    @Spied func `post`(second entry: String)
}

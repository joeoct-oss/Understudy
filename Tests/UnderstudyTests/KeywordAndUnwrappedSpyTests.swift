//
//  KeywordAndUnwrappedSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves once the compiler builds it when a requirement's name is a
/// keyword in backticks, or when it takes or answers a value written as an implicitly unwrapped
/// optional: its spy drops the backticks from its name, and records and answers the value as an
/// optional.
@Suite("Generated doubles of keyword names and implicitly unwrapped values")
struct KeywordAndUnwrappedSpyTests {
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

    @Test("A spy of a ! answer answers an optional as scripted, nil first")
    func unwrappedAnswerIsAnOptional() {
        let protocolLedger = LedgerSpy()
        let classLedger = SpyLedger()
        let protocolFirst: String? = protocolLedger.label()
        let classFirst: String? = classLedger.label()
        protocolLedger.labelSpy.willReturn("protocol")
        classLedger.labelSpy.willReturn("class")

        let protocolLabel: String? = protocolLedger.label()
        let classLabel: String? = classLedger.label()

        #expect(protocolFirst == nil)
        #expect(classFirst == nil)
        #expect(protocolLabel == "protocol")
        #expect(classLabel == "class")
    }

    @Test("A spy of a ! parameter records the argument as an optional")
    func unwrappedParameterIsRecordedAsAnOptional() {
        let protocolLedger = LedgerSpy()
        let classLedger = SpyLedger()

        protocolLedger.greet("Ada")
        classLedger.greet(nil)

        let protocolNames: [String?] = protocolLedger.greetSpy.calls
        let classNames: [String?] = classLedger.greetSpy.calls
        let expectedProtocolNames: [String?] = ["Ada"]
        let expectedClassNames: [String?] = [nil]
        #expect(protocolNames == expectedProtocolNames)
        #expect(classNames == expectedClassNames)
    }
}

/// Keeps a ledger whose entries a test checks.
@GenerateSpies
private protocol Ledger {
    func `repeat`(_ count: Int)
    func label() -> String!
    func greet(_ name: String!)
}

/// A ledger whose answers the test scripts.
///
/// Conformances:
/// - `Ledger`, so a test can pass it where a ledger is expected.
@GenerateSpies
private final class SpyLedger: Ledger {
    @Spied func `repeat`(_ count: Int)
    @Spied func label() -> String!
    @Spied func greet(_ name: String!)
}

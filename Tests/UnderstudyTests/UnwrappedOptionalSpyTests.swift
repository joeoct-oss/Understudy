//
//  UnwrappedOptionalSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves once the compiler builds it when a requirement takes or answers
/// a value written as an implicitly unwrapped optional: its spy records and answers the value as an
/// optional.
@Suite("Generated doubles of implicitly unwrapped values")
struct UnwrappedOptionalSpyTests {
    @Test("A spy of a ! answer answers an optional as scripted, nil first")
    func unwrappedAnswerIsAnOptional() {
        let protocolRoster = RosterSpy()
        let classRoster = SpyRoster()
        let protocolFirst: String? = protocolRoster.label()
        let classFirst: String? = classRoster.label()
        protocolRoster.labelSpy.willReturn("protocol")
        classRoster.labelSpy.willReturn("class")

        let protocolLabel: String? = protocolRoster.label()
        let classLabel: String? = classRoster.label()

        #expect(protocolFirst == nil)
        #expect(classFirst == nil)
        #expect(protocolLabel == "protocol")
        #expect(classLabel == "class")
    }

    @Test("A spy of a ! parameter records the argument as an optional")
    func unwrappedParameterIsRecordedAsAnOptional() {
        let protocolRoster = RosterSpy()
        let classRoster = SpyRoster()

        protocolRoster.greet("Ada")
        classRoster.greet(nil)

        let protocolNames: [String?] = protocolRoster.greetSpy.calls
        let classNames: [String?] = classRoster.greetSpy.calls
        let expectedProtocolNames: [String?] = ["Ada"]
        let expectedClassNames: [String?] = [nil]
        #expect(protocolNames == expectedProtocolNames)
        #expect(classNames == expectedClassNames)
    }
}

/// Keeps a roster of names whose entries a test checks.
@GenerateSpies
private protocol Roster {
    func label() -> String!
    func greet(_ name: String!)
}

/// A roster whose answers the test scripts.
///
/// Conformances:
/// - `Roster`, so a test can pass it where a roster is expected.
@GenerateSpies
private final class SpyRoster: Roster {
    @Spied func label() -> String!
    @Spied func greet(_ name: String!)
}

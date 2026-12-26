//
//  Ledger+Forwarding.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Calls a double passes on to the working fake it stands in front of, unless the test scripts an
/// answer.
extension Ledger {
    /// An answer for a call the double should have passed on: it stops the test, which can't go on
    /// with no answer.
    static func refusingToForward() -> @Sendable (Input) -> Output {
        let message =
            "Understudy: a spy of \(Input.self) that forwards was called for an answer it doesn't have; "
            + "ask it for 'scriptedAnswer(to:)' and pass the call on to the fake when that is nil"
        return stopping(with: message)
    }

    /// The output `answer` gives for `input`, or `nil` when the double passes the call on.
    func scripted(_ answer: Answer, for input: Input) -> Output? {
        guard case .forwarded = answer else {
            return resolve(answer, for: input)
        }
        return nil
    }

    /// Keeps `input` like ``record(_:)``, and gives `nil` for a call the double passes on.
    func recordScripted(_ input: Input) -> Output? {
        let call = recordMatching(input, holding: false)
        for watch in call.watching {
            watch(input)
        }
        return scripted(call.answer, for: input)
    }

    /// Keeps `input` like ``recordHolding(_:isolation:)``, and gives `nil` for a call the double
    /// passes on, once the test resumes it when the test holds it.
    func recordScriptedHolding(_ input: Input, isolation: isolated (any Actor)? = #isolation) async -> Output? {
        await scriptedAnswer(to: recordHoldingCall(input), for: input)
    }
}

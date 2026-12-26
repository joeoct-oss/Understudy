//
//  Ledger+Changing.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Calls whose answer may change their input, for a requirement that takes an `inout` argument.
extension Ledger {
    /// The output `change` gives for `input`, whose change goes nowhere.
    static func output(of change: (inout Input) -> Output, onCopyOf input: Input) -> Output {
        // `var` because `change` takes it `inout`.
        var changed = input
        return change(&changed)
    }

    /// The output `answer` gives for `input`. A `changing` answer changes a copy, since this call
    /// has no `inout` argument to write it back to. An awaited answer stops the test, since a call
    /// that gets here can't wait for it.
    func resolve(_ answer: Answer, for input: Input) -> Output {
        switch answer {
        case .value(let output):
            return output
        case .computed(let compute):
            return compute(input)
        case .changing(let change):
            return Self.output(of: change, onCopyOf: input)
        case .awaited:
            Self.refuseWaiting()
        }
    }

    /// Keeps `input` like ``record(_:)``, as it was before the call, and lets a `changing` answer
    /// change it.
    func record(changing input: inout Input) -> Output {
        finish(recordMatching(input, holding: false), changing: &input)
    }

    /// Keeps `input` like ``record(changing:)``, and when the test holds this call, waits until
    /// the test resumes it. The held call shows the input as it was before the call, and what the
    /// scripted answer changed in `input` stays changed however the test resumes the call.
    func recordHolding(changing input: inout Input, isolation: isolated (any Actor)? = #isolation) async -> Output {
        let recorded = input
        let call = recordMatching(recorded, holding: true)
        for watch in call.watching {
            watch(recorded)
        }
        guard case .changing(let change) = call.answer else {
            return await answer(to: call, for: recorded)
        }
        let scripted = change(&input)
        return await call.hold?(isolation, recorded) ?? scripted
    }

    /// Runs the watchers on `input`, outside the lock, and gives the output of the call's answer,
    /// which may change `input`.
    private func finish(_ call: RecordedCall, changing input: inout Input) -> Output {
        for watch in call.watching {
            watch(input)
        }
        guard case .changing(let change) = call.answer else {
            return resolve(call.answer, for: input)
        }
        return change(&input)
    }
}

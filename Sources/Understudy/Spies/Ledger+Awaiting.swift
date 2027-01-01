//
//  Ledger+Awaiting.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The answers of async calls, which can wait: for the test to resume a held call, and for an async
/// closure to answer.
extension Ledger {
    /// The answer that awaits `compute`, and stops the test for a call that can't wait.
    static func awaiting(
        _ compute: @escaping @Sendable (isolated (any Actor)?, Input) async -> Output
    ) -> Answer {
        let message =
            "Understudy: a spy of \(Input.self) scripted with an async answer was called without await; "
            + "only an async function's spy can wait for one, through 'await spy.respond(to:)'"
        return .awaited(compute, instead: stopping(with: message))
    }

    /// An answer that stops the test with `message`. No test can run it in its own process, so its
    /// message is worked out before, where a test can.
    static func stopping(with message: String) -> @Sendable (Input) -> Output {
        { _ in fatalError(message) }
    }

    /// Keeps the input like ``record(_:)``, and when the test holds this call, waits until the
    /// test resumes it. Runs in the caller's isolation, so its input never leaves it.
    func recordHolding(_ input: Input, isolation: isolated (any Actor)? = #isolation) async -> Output {
        await recordNotingWait(input).output
    }

    /// Keeps the input like ``recordHolding(_:isolation:)``, and gives the answer with whether
    /// the call waited for it, because the test held the call or its answer awaits.
    func recordNotingWait(
        _ input: Input,
        isolation: isolated (any Actor)? = #isolation
    ) async -> (output: Output, waited: Bool) {
        let call = recordHoldingCall(input)
        return (await answer(to: call, for: input), call.waits)
    }

    /// The answer of a recorded async call: the one the test resumes it with when it holds the
    /// call, or else the scripted one. An awaited answer starts only once the call isn't held, and
    /// any other is worked out before the call waits.
    func answer(
        to call: RecordedCall,
        for input: Input,
        isolation: isolated (any Actor)? = #isolation
    ) async -> Output {
        await scriptedAnswer(to: call, for: input) ?? resolve(call.answer, for: input)
    }

    /// The answer of a recorded async call, as ``answer(to:for:isolation:)`` gives it, or `nil` for
    /// a call the double passes on, once the call isn't held.
    func scriptedAnswer(
        to call: RecordedCall,
        for input: Input,
        isolation: isolated (any Actor)? = #isolation
    ) async -> Output? {
        guard case .awaited(let compute, instead: _) = call.answer else {
            let scripted = scripted(call.answer, for: input)
            return await call.hold?(isolation, input) ?? scripted
        }
        if let chosen = await call.hold?(isolation, input) {
            return chosen
        }
        return await compute(isolation, input)
    }
}

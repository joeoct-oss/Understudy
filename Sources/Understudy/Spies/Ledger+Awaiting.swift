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
    /// Stops the test: a call that can't wait got an answer only an async call can wait for.
    static func refuseWaiting() -> Never {
        fatalError(
            "Understudy: a spy of \(Input.self) scripted with an async answer was called without await; "
                + "only an async function's spy can wait for one, through 'await spy.respond(to:)'"
        )
    }

    /// The answer of a recorded async call: the one the test resumes it with when it holds the
    /// call, or else the scripted one. An awaited answer starts only once the call isn't held, and
    /// any other is worked out before the call waits.
    func answer(
        to call: RecordedCall,
        for input: Input,
        isolation: isolated (any Actor)? = #isolation
    ) async -> Output {
        guard case .awaited(let compute) = call.answer else {
            let scripted = resolve(call.answer, for: input)
            return await call.hold?(isolation, input) ?? scripted
        }
        if let chosen = await call.hold?(isolation, input) {
            return chosen
        }
        return await compute(isolation, input)
    }
}

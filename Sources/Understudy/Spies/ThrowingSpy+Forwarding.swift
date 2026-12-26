//
//  ThrowingSpy+Forwarding.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// A spy in front of a working fake: it keeps every call, and the double passes on to the fake each
/// one the test scripts no answer for.
extension ThrowingSpy {
    /// Creates a spy with no answer of its own, for a double in front of a working fake. The double
    /// asks it for ``scriptedAnswer(to:)``, or ``scriptedResponse(to:isolation:)`` in an async
    /// function, and passes the call on when that is `nil`:
    ///
    /// ```swift
    /// func notes(in folder: String) throws -> [Note] {
    ///     try notesSpy.scriptedAnswer(to: folder) ?? notebook.notes(in: folder)
    /// }
    /// ```
    ///
    /// Calling the spy itself stops the test while it has no answer to give.
    public static func forwarding() -> ThrowingSpy {
        ThrowingSpy(ledger: Ledger(answer: .forwarded(instead: Ledger.refusingToForward())))
    }

    /// Gives every later call no answer, so a double in front of a working fake passes it on, as
    /// one from ``forwarding()`` starts. Drops the standing answer, any answers still queued and
    /// any answers by argument.
    ///
    /// Only for a double that asks for ``scriptedAnswer(to:)``: with any other, the next call stops
    /// the test.
    public func willForward() {
        ledger.answerEveryCall(with: .forwarded(instead: Ledger.refusingToForward()))
    }

    /// Keeps `input` and returns or throws the next scripted answer, like calling the spy, or gives
    /// `nil` when the double passes the call on.
    public func scriptedAnswer(to input: Input) throws -> Output? {
        try ledger.recordScripted(input)?.get()
    }

    /// Keeps `input` as it is before the call and gives the next scripted answer, which may change
    /// it, like ``callAsFunction(changing:)``. Gives `nil`, with `input` as it was, when the double
    /// passes the call on.
    public func scriptedAnswer(toChanging input: inout Input) throws -> Output? {
        try ledger.recordScripted(changing: &input)?.get()
    }

    /// Keeps `input` and gives the next scripted answer, like ``respond(to:isolation:)``, or `nil`
    /// when the double passes the call on. A call the test holds with ``holdNextCall()`` waits
    /// first: resumed with its scripted answer, it gives the answer scripted for it, or `nil` when
    /// there is none, so it reaches the fake only then.
    /// Runs in the caller's isolation, so the input never leaves it.
    public func scriptedResponse(
        to input: Input,
        isolation: isolated (any Actor)? = #isolation
    ) async throws -> Output? {
        try await ledger.recordScriptedHolding(input)?.get()
    }

    /// Keeps `input` as it is before the call and gives the next scripted answer, which may change
    /// it, like ``respond(toChanging:isolation:)``. Gives `nil`, with `input` as it was, when the
    /// double passes the call on. Runs in the caller's isolation, so the input never leaves it.
    public func scriptedResponse(
        toChanging input: inout Input,
        isolation: isolated (any Actor)? = #isolation
    ) async throws -> Output? {
        try await ledger.recordScriptedHolding(changing: &input)?.get()
    }
}

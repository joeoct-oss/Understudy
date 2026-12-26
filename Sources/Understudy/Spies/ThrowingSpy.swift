//
//  ThrowingSpy.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(Testing)
    import Testing
#endif

/// A ``Spy`` for a requirement that throws: keeps every input it is called with, in order, and
/// returns or throws as the test scripts it.
///
/// ```swift
/// final class SpyAuthService: AuthService {
///     let signIn = ThrowingSpy<Credentials, Account>(throwing: AuthError.offline)
///
///     func signIn(with credentials: Credentials) async throws -> Account {
///         try signIn(credentials)
///     }
/// }
/// ```
///
/// The test scripts what each call gives like a ``Spy``'s, and by argument with
/// ``willReturn(_:for:)``, ``willThrow(_:for:)``, ``willReturn(_:when:)`` and
/// ``willThrow(_:when:)``.
///
/// Conformances:
/// - `@unchecked Sendable` when `Input` and `Output` are, so a `Sendable` double can hold one;
///   every stored value is read and written under a lock.
public final class ThrowingSpy<Input, Output> {
    /// The calls and answers, under one lock.
    private let ledger: Ledger<Input, Result<Output, any Error>>

    /// Every input the spy was called with, oldest first.
    public var calls: [Input] {
        ledger.calls
    }

    /// The number of calls so far.
    public var callCount: Int {
        calls.count
    }

    /// The most recent input, or `nil` before the first call.
    public var lastCall: Input? {
        calls.last
    }

    /// Whether the spy was called at least once.
    public var wasCalled: Bool {
        !calls.isEmpty
    }

    /// Creates a spy that keeps its calls and answers in `ledger`.
    private init(ledger: Ledger<Input, Result<Output, any Error>>) {
        self.ledger = ledger
    }

    /// Creates a spy that returns `answer` from every call until the test scripts another.
    public init(returning answer: Output) {
        ledger = Ledger(answer: .value(.success(answer)))
    }

    /// Creates a spy that throws `error` from every call until the test scripts another answer.
    public init(throwing error: any Error) {
        ledger = Ledger(answer: .value(.failure(error)))
    }

    /// Creates a spy for a requirement that returns an `AsyncStream` or an `AsyncThrowingStream`:
    /// each call gets a stream of its own, whose feed the test finds in `feeds`. With an `answer`,
    /// every call gets that instead, until the test scripts another.
    ///
    /// ``reset()`` finishes the feeds and forgets them.
    ///
    /// Constraint: `Feed: SpyFeed`, so the spy can make a feed whose stream it answers with.
    public init<Feed: SpyFeed>(returning answer: Output? = nil, feeding feeds: StreamFeeds<Feed>)
    where Feed.Stream == Output {
        ledger = Ledger(answer: answer.map { answer in .success(answer) }, feeding: feeds) { stream in .success(stream)
        }
    }

    /// Creates a spy that answers every call by running `answer` on the call's input.
    public init(answering answer: @escaping @Sendable (Input) throws -> Output) {
        ledger = Ledger(answer: Self.computed(answer))
    }

    /// Turns a throwing answer into one that gives a result, as the ledger keeps them.
    private static func computed(
        _ answer: @escaping @Sendable (Input) throws -> Output
    ) -> Ledger<Input, Result<Output, any Error>>.Answer {
        .computed { input in
            Result {
                try answer(input)
            }
        }
    }

    /// Keeps `input`, then returns or throws the next answer: the newest answer by argument that
    /// matches it, else a queued one if any is left, else the standing one.
    @discardableResult
    public func callAsFunction(_ input: Input) throws -> Output {
        try ledger.record(input).get()
    }

    /// Keeps `input` as it is before the call, then returns or throws the next answer, like calling
    /// the spy, for a requirement that takes an `inout` argument: an answer scripted with
    /// ``willAnswerChanging(_:)`` may change `input`, and any other leaves it as it is.
    @discardableResult
    public func callAsFunction(changing input: inout Input) throws -> Output {
        try ledger.record(changing: &input).get()
    }

    /// Returns `answer` from every later call, dropping any answers still queued and any answers
    /// by argument.
    public func willReturn(_ answer: Output) {
        ledger.answerEveryCall(with: .value(.success(answer)))
    }

    /// Throws `error` from every later call, dropping any answers still queued and any answers by
    /// argument.
    public func willThrow(_ error: any Error) {
        ledger.answerEveryCall(with: .value(.failure(error)))
    }

    /// Gives `first`, then each of `rest`, to the next calls, once each, and then goes back to the
    /// standing answer. A success is returned and a failure is thrown. Replaces any answers still
    /// queued.
    ///
    /// Answers by argument stay in front: a queued answer goes to the next call that no
    /// ``willReturn(_:for:)``, ``willThrow(_:for:)``, ``willReturn(_:when:)`` or
    /// ``willThrow(_:when:)`` answers, and a call answered by argument leaves the queue as it is.
    public func willGiveNext(
        _ first: Result<Output, any Error>,
        then rest: Result<Output, any Error>...
    ) {
        ledger.answerNextCalls(with: CollectionOfOne(first) + rest)
    }

    /// Answers every later call by running `answer` on the call's input, dropping any answers
    /// still queued and any answers by argument.
    public func willAnswer(_ answer: @escaping @Sendable (Input) throws -> Output) {
        ledger.answerEveryCall(with: Self.computed(answer))
    }

    /// Answers every later call by running `answer` on the call's input, which `answer` may change,
    /// as the real function changes its `inout` argument. Drops any answers still queued and any
    /// answers by argument. What `answer` changed before it threw stays changed, as in a real
    /// function, and ``calls`` keeps the input as it was before the call.
    ///
    /// ```swift
    /// parser.readSpy.willAnswerChanging { text in
    ///     guard let last = text.popLast() else {
    ///         throw ParseError.empty
    ///     }
    ///     return last
    /// }
    /// ```
    ///
    /// A requirement with several parameters gives `answer` the labelled tuple of them all. Only
    /// what it changes in an `inout` one reaches the caller; a change to any other argument, or to
    /// the input of a requirement with no `inout` parameter, is dropped.
    public func willAnswerChanging(_ answer: @escaping @Sendable (inout Input) throws -> Output) {
        ledger.answerEveryCall(
            with: .changing { input in
                Result {
                    try answer(&input)
                }
            }
        )
    }

    /// Returns `answer` from every later call whose input `matches` accepts, in front of every
    /// answer scripted before it.
    ///
    /// A call gets the newest answer by argument that matches it; a call none matches gets the
    /// next queued answer, or else the standing one, as before. ``willReturn(_:)``,
    /// ``willThrow(_:)``, ``willAnswer(_:)-v691`` and ``willAnswerChanging(_:)`` drop it, since
    /// they answer every later call, and ``reset()`` keeps it. `matches` runs outside the spy's
    /// lock, before the call is recorded, so it may read the spy and sees the calls before this
    /// one. An expectation takes its condition as `where:` instead, in
    /// ``expect(times:where:sourceLocation:)-(Int,_,_)``.
    public func willReturn(_ answer: Output, when matches: @escaping @Sendable (Input) -> Bool) {
        ledger.answer(.success(answer), whenCallMatches: matches)
    }

    /// Throws `error` from every later call whose input `matches` accepts, in front of every
    /// answer scripted before it, as ``willReturn(_:when:)`` returns.
    ///
    /// ```swift
    /// auth.signInSpy.willThrow(AuthError.locked, when: { credentials in credentials.isLocked })
    /// ```
    public func willThrow(_ error: any Error, when matches: @escaping @Sendable (Input) -> Bool) {
        ledger.answer(.failure(error), whenCallMatches: matches)
    }

    /// Keeps `input`, then returns or throws the next answer, like calling the spy, for an async
    /// requirement: when the test holds this call with ``holdNextCall()``, it waits until the test
    /// resumes it. Runs in the caller's isolation, so the input never leaves it.
    public func respond(to input: Input, isolation: isolated (any Actor)? = #isolation) async throws -> Output {
        try await ledger.recordHolding(input).get()
    }

    /// Keeps `input` as it is before the call, then returns or throws the next answer, like
    /// ``callAsFunction(changing:)``, for an async requirement: when the test holds this call with
    /// ``holdNextCall()``, it waits until the test resumes it. What the scripted answer changed in
    /// `input` stays changed however the test resumes the call. Runs in the caller's isolation, so
    /// the input never leaves it.
    public func respond(
        toChanging input: inout Input,
        isolation: isolated (any Actor)? = #isolation
    ) async throws -> Output {
        try await ledger.recordHolding(changing: &input).get()
    }

    /// Answers like ``respond(to:isolation:)``, and says whether the call waited for its answer,
    /// because the test held it or its answer awaits, for the packages' own doubles, such as
    /// `UnderstudyHTTP`'s server, that time what comes after an answer from when it was given.
    package func respondNotingWait(
        to input: Input,
        isolation: isolated (any Actor)? = #isolation
    ) async throws -> (output: Output, waited: Bool) {
        let (outcome, waited) = await ledger.recordNotingWait(input)
        return (try outcome.get(), waited)
    }

    /// Forgets every call and every expectation, so the test can check what happens next on its
    /// own. Keeps what the test scripted: the standing answer, answers by argument, answers queued
    /// for the next calls, and calls the test holds. A spy made with ``init(returning:feeding:)``
    /// also finishes its feeds and forgets them.
    public func reset() {
        ledger.reset()
    }

    /// Runs `body` on every later call, for ``CallOrder``.
    func onEveryCall(_ body: @escaping () -> Void) {
        ledger.watch { _ in
            body()
        }
    }

    #if canImport(Testing)
        /// Expects `times` calls that `matches` accepts; any call by default. The spy becomes
        /// strict: ``verify(sourceLocation:)``, or `.verifiesMocks` when the test ends, then
        /// reports each expectation not met, at `sourceLocation`, and each call no expectation
        /// accepts.
        public func expect(
            times: Int = 1,
            where matches: @escaping @Sendable (Input) -> Bool = { _ in true },
            sourceLocation: VerificationLocation = #_sourceLocation
        ) {
            ledger.expect(.exactly(times), where: matches, site: sourceLocation)
        }

        /// Expects no calls at all. The spy becomes strict, so ``verify(sourceLocation:)``, or
        /// `.verifiesMocks` when the test ends, reports every call.
        public func expectNoCalls() {
            ledger.expectNoCalls()
        }

        /// Reports, as a Swift Testing issue at the test's line, every expectation not met and
        /// every call nobody expected, and gives the problems back. Reports nothing for a spy with
        /// no expectations.
        @discardableResult
        public func verify(sourceLocation: VerificationLocation = #_sourceLocation) -> [String] {
            report(ledger.reportProblems(), at: sourceLocation)
        }

        /// Expects a number of calls in `times` that `matches` accepts, such as `1...` for at least
        /// one, `...3` for at most three or `1...5` for between one and five; any call by default.
        /// Every range type works. The spy becomes strict, as with an exact count: each call
        /// `matches` accepts is expected, and ``verify(sourceLocation:)``, or `.verifiesMocks` when
        /// the test ends, reports the range in words at `sourceLocation` when the count is outside
        /// it. `times: 0...` allows the calls without asking for any. A range with no count in it,
        /// such as `5..<5`, is reported, never met.
        ///
        /// ```swift
        /// loader.loadSpy.expect(times: 1...3, where: { path in path.hasPrefix("/cache") })
        /// ```
        public func expect(
            times: some RangeExpression<Int> & Sendable,
            where matches: @escaping @Sendable (Input) -> Bool = { _ in true },
            sourceLocation: VerificationLocation = #_sourceLocation
        ) {
            ledger.expect(CallCount(times), where: matches, site: sourceLocation)
        }
    #endif

}

// Constraint: `Output == Void`, because only a requirement that returns nothing has an answer
// the spy can give without the test choosing one.
extension ThrowingSpy where Output == Void {
    /// Creates a spy for a requirement that returns nothing, so it needs no answer. It returns
    /// until the test scripts an error.
    public convenience init() {
        self.init(returning: ())
    }
}

extension ThrowingSpy where Input == Void {
    /// Keeps the call, then returns or throws the next answer, for a requirement that takes
    /// nothing.
    @discardableResult
    public func callAsFunction() throws -> Output {
        try callAsFunction(())
    }
}

extension ThrowingSpy: @unchecked Sendable where Input: Sendable, Output: Sendable { }

extension ThrowingSpy where Input: Equatable {
    /// Returns `answer` from every later call with `input`, in front of every answer scripted
    /// before it, as ``willReturn(_:when:)`` does for the inputs a condition accepts.
    public func willReturn(_ answer: Output, for input: Input) {
        ledger.answer(.success(answer), whenCallMatches: { recorded in recorded == input })
    }

    /// Throws `error` from every later call with `input`, in front of every answer scripted
    /// before it, as ``willThrow(_:when:)`` does for the inputs a condition accepts.
    ///
    /// ```swift
    /// auth.signInSpy.willThrow(AuthError.locked, for: .blockedUser)
    /// ```
    public func willThrow(_ error: any Error, for input: Input) {
        ledger.answer(.failure(error), whenCallMatches: { recorded in recorded == input })
    }

    #if canImport(Testing)
        /// Expects a number of calls with `input` in `times`, such as `1...` for at least one or
        /// `...1` for at most one. Every range type works. The spy becomes strict, as with an exact
        /// count: ``verify(sourceLocation:)``, or `.verifiesMocks` when the test ends, reports the
        /// range in words at `sourceLocation` when the count is outside it, and each call no
        /// expectation accepts. A range with no count in it, such as `5..<5`, is reported, never
        /// met.
        ///
        /// ```swift
        /// loader.loadSpy.expect("/settings", times: ...1)
        /// ```
        public func expect(
            _ input: Input,
            times: some RangeExpression<Int> & Sendable,
            sourceLocation: VerificationLocation = #_sourceLocation
        ) {
            ledger.expect(CallCount(times), of: input, site: sourceLocation)
        }

        /// Expects `times` calls with `input`. The spy becomes strict: ``verify(sourceLocation:)``,
        /// or `.verifiesMocks` when the test ends, then reports each expectation not met, at
        /// `sourceLocation`, and each call no expectation accepts.
        public func expect(_ input: Input, times: Int = 1, sourceLocation: VerificationLocation = #_sourceLocation) {
            ledger.expect(.exactly(times), of: input, site: sourceLocation)
        }
    #endif
}

extension ThrowingSpy where Input: Sendable {
    /// The oldest call not yet given out by this function, from any task, waiting up to `seconds`
    /// for one; `nil` when none comes in time. Each call is given out once, so a call made before
    /// the test starts waiting still counts.
    public func nextCall(within seconds: Double = 1) async -> Input? {
        await ledger.nextCall(within: seconds)
    }
}

extension ThrowingSpy where Input: Sendable, Output: Sendable {
    /// Holds the next async call not yet held: that call waits in ``respond(to:isolation:)`` until
    /// the test resumes it, with an answer, an error or its scripted answer.
    public func holdNextCall() -> HeldCall<Input, Output, any Error> {
        let held = HeldCall<Input, Output, any Error>()
        ledger.holdNextCall { isolation, input in
            await held.arrive(isolation: isolation, input: input)
        }
        return held
    }
}

// Constraint: `Input` and `Output` are `Sendable`, because the answer runs off the caller's
// isolation.
extension ThrowingSpy where Input: Sendable, Output: Sendable {
    /// Creates a spy for an async requirement that answers every call by awaiting `answer` on the
    /// call's input. Call it with ``respond(to:isolation:)``: a call without `await` can't wait for
    /// the answer, so it stops the test.
    public convenience init(answering answer: @escaping @Sendable (Input) async throws -> Output) {
        self.init(ledger: Ledger(answer: Self.awaited(answer)))
    }

    /// Turns an async answer into one the ledger runs in the caller's isolation, which gives a
    /// result.
    private static func awaited(
        _ answer: @escaping @Sendable (Input) async throws -> Output
    ) -> Ledger<Input, Result<Output, any Error>>.Answer {
        Ledger.awaiting { _, input in
            do {
                return .success(try await answer(input))
            } catch {
                return .failure(error)
            }
        }
    }

    /// Answers every later call by awaiting `answer` on the call's input, dropping any answers
    /// still queued and any answers by argument. Swift picks it for a closure with an `await` in
    /// it, and an error `answer` throws reaches the caller.
    ///
    /// ```swift
    /// loader.loadSpy.willAnswer { path in
    ///     try await cache.value(at: path)
    /// }
    /// ```
    ///
    /// Only an async requirement's spy can wait for the answer, through ``respond(to:isolation:)``.
    /// Calling the spy of any other requirement stops the test. When the test holds the call,
    /// `answer` starts once the test resumes the call with its scripted answer, and never runs when
    /// the test resumes it with another.
    public func willAnswer(_ answer: @escaping @Sendable (Input) async throws -> Output) {
        ledger.answerEveryCall(with: Self.awaited(answer))
    }
}

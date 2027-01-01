//
//  Spy.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(Testing)
    import Testing
#endif

/// Stands in for one requirement of a test double: keeps every input it is called with, in order,
/// and answers each call as the test scripts it.
///
/// A test double holds one spy per requirement and calls it from the requirement's body:
///
/// ```swift
/// final class SpyCatalog: ProductCatalog {
///     let productByID = Spy<Int, Product?>(returning: nil)
///
///     func product(id: Int) -> Product? {
///         productByID(id)
///     }
/// }
/// ```
///
/// The test scripts the answers with ``willReturn(_:)``, ``willReturnNext(_:then:)``,
/// ``willAnswer(_:)-psgp`` or, for an `inout` argument, ``willAnswerChanging(_:)``, or by argument
/// with ``willReturn(_:for:)`` and ``willReturn(_:when:)``, and checks the calls with ``calls``. A
/// requirement with several parameters records a labelled tuple, such as
/// `Spy<(id: Int, force: Bool), Void>`.
///
/// A spy carries no actor, so it works in a main-actor double and in a `Sendable` one alike.
///
/// Conformances:
/// - `@unchecked Sendable` when `Input` and `Output` are, so a `Sendable` double can hold one;
///   every stored value is read and written under a lock.
public final class Spy<Input, Output> {
    /// The calls and answers, under one lock.
    let ledger: Ledger<Input, Output>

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
    init(ledger: Ledger<Input, Output>) {
        self.ledger = ledger
    }

    /// Creates a spy that answers every call with `answer` until the test scripts another.
    public init(returning answer: Output) {
        ledger = Ledger(answer: .value(answer))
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
        ledger = Ledger(answer: answer, feeding: feeds) { stream in stream }
    }

    /// Creates a spy that answers every call by running `answer` on the call's input.
    public init(answering answer: @escaping @Sendable (Input) -> Output) {
        ledger = Ledger(answer: .computed(answer))
    }

    /// Keeps `input` and gives the next answer: the newest answer by argument that matches it, else
    /// a queued one if any is left, else the standing one.
    @discardableResult
    public func callAsFunction(_ input: Input) -> Output {
        ledger.record(input)
    }

    /// Keeps `input` as it is before the call and gives the next answer, like calling the spy, for
    /// a requirement that takes an `inout` argument: an answer scripted with
    /// ``willAnswerChanging(_:)`` may change `input`, and any other leaves it as it is.
    ///
    /// ```swift
    /// func normalize(_ text: inout String) {
    ///     normalizeSpy(changing: &text)
    /// }
    /// ```
    @discardableResult
    public func callAsFunction(changing input: inout Input) -> Output {
        ledger.record(changing: &input)
    }

    /// Answers every later call with `answer`, dropping any answers still queued and any answers
    /// by argument.
    public func willReturn(_ answer: Output) {
        ledger.answerEveryCall(with: .value(answer))
    }

    /// Answers the next calls with `first`, then each of `rest`, once each, and then goes back to
    /// the standing answer. Replaces any answers still queued.
    ///
    /// Answers by argument stay in front: a queued answer goes to the next call that no
    /// ``willReturn(_:for:)`` or ``willReturn(_:when:)`` answers, and a call answered by argument
    /// leaves the queue as it is.
    public func willReturnNext(_ first: Output, then rest: Output...) {
        ledger.answerNextCalls(with: CollectionOfOne(first) + rest)
    }

    /// Answers every later call by running `answer` on the call's input, dropping any answers
    /// still queued and any answers by argument.
    public func willAnswer(_ answer: @escaping @Sendable (Input) -> Output) {
        ledger.answerEveryCall(with: .computed(answer))
    }

    /// Answers every later call by running `answer` on the call's input, which `answer` may change,
    /// as the real function changes its `inout` argument. Drops any answers still queued and any
    /// answers by argument. ``calls`` keeps the input as it was before the call.
    ///
    /// ```swift
    /// normalizer.normalizeSpy.willAnswerChanging { text in
    ///     text = text.lowercased()
    /// }
    /// ```
    ///
    /// A requirement with several parameters gives `answer` the labelled tuple of them all. Only
    /// what it changes in an `inout` one reaches the caller; a change to any other argument, or to
    /// the input of a requirement with no `inout` parameter, is dropped.
    public func willAnswerChanging(_ answer: @escaping @Sendable (inout Input) -> Output) {
        ledger.answerEveryCall(with: .changing(answer))
    }

    /// Answers every later call whose input `matches` accepts with `answer`, in front of every
    /// answer scripted before it.
    ///
    /// A call gets the newest answer by argument that matches it; a call none matches gets the
    /// next queued answer, or else the standing one, as before. ``willReturn(_:)``,
    /// ``willAnswer(_:)-psgp`` and ``willAnswerChanging(_:)`` drop it, since they answer every
    /// later call, and ``reset()`` keeps it.
    /// `matches` runs outside the spy's lock, before the call is recorded, so it may read the spy
    /// and sees the calls before this one. An expectation takes its
    /// condition as `where:` instead, in ``expect(times:where:sourceLocation:)-(Int,_,_)``.
    ///
    /// ```swift
    /// pricing.priceSpy.willReturn(0, when: { productID in productID > 100 })
    /// ```
    public func willReturn(_ answer: Output, when matches: @escaping @Sendable (Input) -> Bool) {
        ledger.answer(answer, whenCallMatches: matches)
    }

    /// Keeps `input` and gives the next answer, like calling the spy, for an async requirement:
    /// when the test holds this call with ``holdNextCall()``, it waits until the test resumes it.
    /// Runs in the caller's isolation, so the input never leaves it.
    public func respond(to input: Input, isolation: isolated (any Actor)? = #isolation) async -> Output {
        await ledger.recordHolding(input)
    }

    /// Keeps `input` as it is before the call and gives the next answer, like
    /// ``callAsFunction(changing:)``, for an async requirement: when the test holds this call with
    /// ``holdNextCall()``, it waits until the test resumes it. What the scripted answer changed in
    /// `input` stays changed however the test resumes the call. Runs in the caller's isolation, so
    /// the input never leaves it.
    public func respond(
        toChanging input: inout Input,
        isolation: isolated (any Actor)? = #isolation
    ) async -> Output {
        await ledger.recordHolding(changing: &input)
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

        /// Expects a number of calls in `times` that `matches` accepts, such as `1...` for at least
        /// one, `...3` for at most three or `1...5` for between one and five; any call by default.
        /// Every range type works. The spy becomes strict, as with an exact count: each call
        /// `matches` accepts is expected, and ``verify(sourceLocation:)``, or `.verifiesMocks` when
        /// the test ends, reports the range in words at `sourceLocation` when the count is outside
        /// it. `times: 0...` allows the calls without asking for any. A range with no count in it,
        /// such as `5..<5`, is reported, never met.
        ///
        /// ```swift
        /// analytics.trackSpy.expect(times: 1...5, where: { event in event.hasPrefix("view") })
        /// ```
        public func expect(
            times: some RangeExpression<Int> & Sendable,
            where matches: @escaping @Sendable (Input) -> Bool = { _ in true },
            sourceLocation: VerificationLocation = #_sourceLocation
        ) {
            ledger.expect(CallCount(times), where: matches, site: sourceLocation)
        }

        /// Expects no calls at all. The spy becomes strict, so ``verify(sourceLocation:)``, or
        /// `.verifiesMocks` when the test ends, reports every call.
        public func expectNoCalls() {
            ledger.expectNoCalls()
        }

        /// Fails the test, a Swift Testing or an XCTest one, with every expectation not met and
        /// every call nobody expected, each naming the test's line, and gives the problems back.
        /// Reports nothing for a spy with no expectations.
        @discardableResult
        public func verify(sourceLocation: VerificationLocation = #_sourceLocation) -> [String] {
            report(ledger.reportProblems(), at: sourceLocation)
        }
    #endif

}

extension Spy where Output == Void {
    /// Creates a spy for a requirement that returns nothing, so it needs no answer.
    public convenience init() {
        self.init(returning: ())
    }
}

extension Spy where Input == Void {
    /// Keeps the call and gives the next answer, for a requirement that takes nothing.
    @discardableResult
    public func callAsFunction() -> Output {
        callAsFunction(())
    }
}

extension Spy: @unchecked Sendable where Input: Sendable, Output: Sendable { }

extension Spy where Input: Equatable {
    /// Answers every later call with `input` with `answer`, in front of every answer scripted
    /// before it, as ``willReturn(_:when:)`` does for the inputs a condition accepts.
    ///
    /// ```swift
    /// catalog.productSpy.willReturn(.lamp, for: 1)
    /// ```
    public func willReturn(_ answer: Output, for input: Input) {
        ledger.answer(answer, whenCallMatches: { recorded in recorded == input })
    }

    #if canImport(Testing)
        /// Expects `times` calls with `input`. The spy becomes strict: ``verify(sourceLocation:)``,
        /// or `.verifiesMocks` when the test ends, then reports each expectation not met, at
        /// `sourceLocation`, and each call no expectation accepts.
        public func expect(_ input: Input, times: Int = 1, sourceLocation: VerificationLocation = #_sourceLocation) {
            ledger.expect(.exactly(times), of: input, site: sourceLocation)
        }

        /// Expects a number of calls with `input` in `times`, such as `1...` for at least one or
        /// `...1` for at most one. Every range type works. The spy becomes strict, as with an exact
        /// count: ``verify(sourceLocation:)``, or `.verifiesMocks` when the test ends, reports the
        /// range in words at `sourceLocation` when the count is outside it, and each call no
        /// expectation accepts. A range with no count in it, such as `5..<5`, is reported, never
        /// met.
        ///
        /// ```swift
        /// analytics.trackSpy.expect("opened", times: 1...)
        /// ```
        public func expect(
            _ input: Input,
            times: some RangeExpression<Int> & Sendable,
            sourceLocation: VerificationLocation = #_sourceLocation
        ) {
            ledger.expect(CallCount(times), of: input, site: sourceLocation)
        }
    #endif
}

extension Spy where Input: Sendable {
    /// The oldest call not yet given out by this function, from any task, waiting up to `seconds`
    /// for one; `nil` when none comes in time. Each call is given out once, so a call made before
    /// the test starts waiting still counts.
    public func nextCall(within seconds: Double = 1) async -> Input? {
        await ledger.nextCall(within: seconds)
    }
}

extension Spy where Input: Sendable, Output: Sendable {
    /// Holds the next async call not yet held: that call waits in ``respond(to:isolation:)`` until
    /// the test resumes it.
    public func holdNextCall() -> HeldCall<Input, Output, Never> {
        let held = HeldCall<Input, Output, Never>()
        ledger.holdNextCall { isolation, input in
            switch await held.arrive(isolation: isolation, input: input) {
            case .success(let answer):
                return answer
            case nil:
                return nil
            }
        }
        return held
    }
}

// Constraint: `Input` and `Output` are `Sendable`, because the answer runs off the caller's
// isolation.
extension Spy where Input: Sendable, Output: Sendable {
    /// Creates a spy for an async requirement that answers every call by awaiting `answer` on the
    /// call's input. Call it with ``respond(to:isolation:)``: a call without `await` can't wait for
    /// the answer, so it stops the test.
    public convenience init(answering answer: @escaping @Sendable (Input) async -> Output) {
        self.init(ledger: Ledger(answer: Self.awaited(answer)))
    }

    /// Turns an async answer into one the ledger runs in the caller's isolation.
    private static func awaited(
        _ answer: @escaping @Sendable (Input) async -> Output
    ) -> Ledger<Input, Output>.Answer {
        Ledger.awaiting { _, input in
            await answer(input)
        }
    }

    /// Answers every later call by awaiting `answer` on the call's input, dropping any answers
    /// still queued and any answers by argument. Swift picks it for a closure with an `await` in
    /// it.
    ///
    /// ```swift
    /// loader.loadSpy.willAnswer { path in
    ///     await cache.value(at: path)
    /// }
    /// ```
    ///
    /// Only an async requirement's spy can wait for the answer, through ``respond(to:isolation:)``.
    /// Calling the spy of any other requirement stops the test. When the test holds the call,
    /// `answer` starts once the test resumes the call with its scripted answer, and never runs when
    /// the test resumes it with another.
    public func willAnswer(_ answer: @escaping @Sendable (Input) async -> Output) {
        ledger.answerEveryCall(with: Self.awaited(answer))
    }
}

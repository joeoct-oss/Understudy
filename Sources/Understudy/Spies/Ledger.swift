//
//  Ledger.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// Keeps a spy's calls and answers under one lock, so a spy can be called from any thread.
///
/// The spies share it: `Spy` keeps plain answers, and `ThrowingSpy` keeps results.
///
/// Conformances:
/// - `@unchecked Sendable` when `Input` and `Output` are, because every stored value is read and
///   written only under `lock`.
final class Ledger<Input, Output> {
    /// A held call: runs in the caller's isolation, takes the call's input and the answer the spy
    /// would have given, and gives the answer the call returns.
    typealias Hold = (isolated (any Actor)?, Input, Output) async -> Output

    /// Guards every stored value below.
    private let lock = NSLock()

    /// Every input, oldest first. `var` because each call adds one; only ``record(_:)`` adds.
    private var recordedCalls: [Input] = []

    /// The answer for every call once the queue is empty. `var` because a test can replace it;
    /// only ``answerEveryCall(with:)`` changes it.
    private var standingAnswer: Answer

    /// Answers by argument, oldest first, in front of the queued and standing answers: a call
    /// gets the newest one that matches it. `var` because a test adds rules; only
    /// ``answer(_:whenCallMatches:)`` adds, and ``answerEveryCall(with:)`` drops them.
    private var rules: [Rule] = []

    /// Whether ``rules`` holds any, kept beside it because a call reads it first: in a debug build,
    /// asking a generic array whether it is empty costs a call about a third more. `var` because
    /// it follows ``rules``; only ``answer(_:whenCallMatches:)`` and ``answerEveryCall(with:)``
    /// change it.
    private var hasRules = false

    /// One-off answers in front of the standing one, next first. `var` because each call takes
    /// one; only ``record(_:)`` and the two `answer…` functions change it.
    private var queuedAnswers: [Output] = []

    /// Runs on each later call, outside the lock, with the call's input: for ``CallOrder`` and
    /// for tasks waiting on a call. `var` because watchers come and go; only ``watch(_:)`` and the
    /// waiting code change it.
    private var watchers: [Int: (Input) -> Void] = [:]

    /// The key the next watcher gets. `var` because each watcher takes one.
    private var nextWatcherKey = 0

    /// How many calls ``nextCall(within:)`` has handed out, oldest first. `var` because each
    /// handed-out call moves it on.
    private var handedOut = 0

    /// Calls the test holds, next first: each takes one call's input and the answer the spy would
    /// have given, and gives the answer the call returns once the test resumes it. `var` because
    /// each held call takes one; only ``holdNextCall(_:)`` adds.
    private var holds: [Hold] = []

    /// What the test expects, in the order it said so. `var` because each expectation adds one.
    private var expectations: [Expectation] = []

    /// Whether the spy is strict: set once the test expects anything, even no calls at all. `var`
    /// because ``expect(_:)`` and ``expectNoCalls()`` set it, and ``reset()`` clears it.
    private var isStrict = false

    /// The identity of each problem ``verify(sourceLocation:)`` has reported, so
    /// `.verifiesMocks` reports only the rest. `var` because each report adds its problems; only
    /// ``reportProblems()`` adds, and ``reset()`` clears.
    private var reported: Set<VerificationProblem.Identity> = []

    /// Every input, oldest first.
    var calls: [Input] {
        synchronized {
            recordedCalls
        }
    }

    /// Creates a ledger with no calls that answers with `answer`.
    init(answer: Answer) {
        standingAnswer = answer
    }

    /// Runs `body` while holding the lock.
    ///
    /// Not `NSLock.withLock`, which Apple platforms have only from iOS 17 and macOS 14.
    private func synchronized<Value>(_ body: () -> Value) -> Value {
        lock.lock()
        defer {
            lock.unlock()
        }
        return body()
    }

    /// Keeps the input, then gives the newest rule's answer that matches it, or else the next
    /// queued answer, or else the standing one.
    ///
    /// A computed answer, the rules' matchers and the watchers run outside the lock, so they may
    /// call the spy again. A spy with no rules takes the lock once, as before rules existed.
    /// Takes the lock itself, not through ``synchronized(_:)``, because every call to a spy comes
    /// through here and the closure costs a debug build about a quarter of the call. An async
    /// function can't take an `NSLock` directly, so ``recordHolding(_:isolation:)`` still uses it.
    func record(_ input: Input) -> Output {
        lock.lock()
        guard !hasRules else {
            let scriptedRules = rules
            lock.unlock()
            return finish(recordMatching(input, by: scriptedRules, holding: false), for: input)
        }
        recordedCalls.append(input)
        let answer = nextAnswer()
        let watching = currentWatchers()
        lock.unlock()
        for watch in watching {
            watch(input)
        }
        return resolve(answer, for: input)
    }

    /// Keeps the input like ``record(_:)``, and when the test holds this call, waits until the
    /// test resumes it. Runs in the caller's isolation, so its input never leaves it.
    func recordHolding(_ input: Input, isolation: isolated (any Actor)? = #isolation) async -> Output {
        await recordNotingHold(input).output
    }

    /// Keeps the input like ``recordHolding(_:isolation:)``, and gives the answer with whether
    /// the test held the call.
    func recordNotingHold(
        _ input: Input,
        isolation: isolated (any Actor)? = #isolation
    ) async -> (output: Output, wasHeld: Bool) {
        let (recordedAtOnce, scriptedRules) = synchronized { () -> (RecordedCall?, [Rule]) in
            hasRules ? (nil, rules) : (recordCall(input, matching: nil, holding: true), [])
        }
        let call = recordedAtOnce ?? recordMatching(input, by: scriptedRules, holding: true)
        let scripted = finish(call, for: input)
        guard let hold = call.hold else {
            return (scripted, false)
        }
        return (await hold(isolation, input, scripted), true)
    }

    /// Records a call with `input` under the newest rule that matches it, for a call that may
    /// change its input.
    func recordMatching(_ input: Input, holding: Bool) -> RecordedCall {
        let scriptedRules = synchronized {
            rules
        }
        return recordMatching(input, by: scriptedRules, holding: holding)
    }

    /// Finds the newest of `scriptedRules` that matches `input`, outside the lock, then records
    /// the call under it. The call is recorded and takes its queued answer in one hold of the
    /// lock, so calls that match no rule take the queue in the order ``calls`` shows them, and a
    /// matcher sees the calls before this one.
    private func recordMatching(_ input: Input, by scriptedRules: [Rule], holding: Bool) -> RecordedCall {
        let matched = scriptedRules.last { rule in rule.matches(input) }
        return synchronized {
            recordCall(input, matching: matched, holding: holding)
        }
    }

    /// Keeps `input`, and gives `matched`'s answer, or else the next queued or standing one, with
    /// the watchers and, when `holding`, the next hold. Called under the lock.
    private func recordCall(_ input: Input, matching matched: Rule?, holding: Bool) -> RecordedCall {
        recordedCalls.append(input)
        let hold = holding && !holds.isEmpty ? holds.removeFirst() : nil
        let answer = matched.map { rule in Answer.value(rule.answer) } ?? nextAnswer()
        return RecordedCall(answer: answer, watching: currentWatchers(), hold: hold)
    }

    /// Runs the watchers on `input`, outside the lock, and gives the output of the call's answer.
    private func finish(_ call: RecordedCall, for input: Input) -> Output {
        for watch in call.watching {
            watch(input)
        }
        return resolve(call.answer, for: input)
    }

    /// The next queued answer, or else the standing one. Called under the lock.
    private func nextAnswer() -> Answer {
        guard queuedAnswers.isEmpty else {
            return Answer.value(queuedAnswers.removeFirst())
        }
        return standingAnswer
    }

    /// The watchers to run for a call, copied so they run outside the lock; no copy when there are
    /// none, as on most calls. Called under the lock.
    private func currentWatchers() -> [(Input) -> Void] {
        watchers.isEmpty ? [] : Array(watchers.values)
    }

    /// A key no other watcher has, so adding a watcher never replaces another. Called under the
    /// lock.
    private func newWatcherKey() -> Int {
        defer {
            nextWatcherKey += 1
        }
        return nextWatcherKey
    }

    /// The output `answer` gives for `input`. A `changing` answer changes a copy, since this call
    /// has no `inout` argument to write it back to.
    func resolve(_ answer: Answer, for input: Input) -> Output {
        switch answer {
        case .value(let output):
            return output
        case .computed(let compute):
            return compute(input)
        case .changing(let change):
            return Self.output(of: change, onCopyOf: input)
        }
    }

    /// Answers every later call with `answer`, dropping any rules and queued answers.
    func answerEveryCall(with answer: Answer) {
        synchronized {
            standingAnswer = answer
            rules.removeAll()
            hasRules = false
            queuedAnswers.removeAll()
        }
    }

    /// Answers every later call that `matches` accepts with `answer`, in front of the rules
    /// before it, the queued answers and the standing one.
    func answer(_ answer: Output, whenCallMatches matches: @escaping (Input) -> Bool) {
        synchronized {
            rules.append(Rule(matches: matches, answer: answer))
            hasRules = true
        }
    }

    /// Answers the next calls with `answers`, once each and in order, replacing any queued ones.
    func answerNextCalls(with answers: [Output]) {
        synchronized {
            queuedAnswers = answers
        }
    }

    /// Holds the next async call not yet held, with `hold`.
    func holdNextCall(_ hold: @escaping Hold) {
        synchronized {
            holds.append(hold)
        }
    }

    /// Runs `watch` on every later call, and gives the key that stops it.
    @discardableResult
    func watch(_ watch: @escaping (Input) -> Void) -> Int {
        synchronized {
            let key = newWatcherKey()
            watchers[key] = watch
            return key
        }
    }

    /// Forgets every call, what ``nextCall(within:)`` handed out, and every expectation, and keeps
    /// the answers, the rules, the held calls and the watchers.
    func reset() {
        synchronized {
            recordedCalls.removeAll()
            handedOut = 0
            expectations.removeAll()
            isStrict = false
            reported.removeAll()
        }
    }

    /// Adds an expectation, which makes the spy strict, and lists the spy with `.verifiesMocks`
    /// when the test runs with it.
    func expect(_ expectation: Expectation) {
        synchronized {
            expectations.append(expectation)
            isStrict = true
        }
        MockRegistry.current.get()?.register(self)
    }

    /// Expects `count` calls that `matches` accepts, set at `site`, named "a matching input" in a
    /// report: the `where:` form of each spy's `expect`.
    func expect(_ count: CallCount, where matches: @escaping (Input) -> Bool, site: ExpectationSite?) {
        expect(Expectation(matches: matches, count: count, description: "a matching input", site: site))
    }

    /// Makes the spy strict with no expectations, so any call is unexpected, and lists the spy
    /// with `.verifiesMocks` when the test runs with it.
    func expectNoCalls() {
        synchronized {
            isStrict = true
        }
        MockRegistry.current.get()?.register(self)
    }

    /// Every problem, in words, for ``verify(sourceLocation:)``, which remembers them so
    /// `.verifiesMocks` doesn't report them again.
    func reportProblems() -> [String] {
        let found = problems()
        synchronized {
            reported.formUnion(found.map(\.id))
        }
        return found.map(\.message)
    }

    /// The problems found now that ``reportProblems()`` didn't report. An unmet expectation
    /// whose call count changed since is a new problem.
    func unreportedProblems() -> [VerificationProblem] {
        let alreadyReported = synchronized {
            reported
        }
        return problems().filter { problem in !alreadyReported.contains(problem.id) }
    }

    /// Every expectation not met and every call nobody expected, each with the `expect` it is
    /// about. Empty when the spy isn't strict.
    private func problems() -> [VerificationProblem] {
        let (calls, expected, strict) = synchronized {
            (recordedCalls, expectations, isStrict)
        }
        guard strict else {
            return []
        }
        let missed = expected.enumerated().compactMap { index, expectation -> VerificationProblem? in
            let count = calls.filter(expectation.matches).count
            guard !expectation.count.isMet(by: count) else {
                return nil
            }
            let message = expectation.count.problem(got: count, with: expectation.description)
            return VerificationProblem(id: .unmet(index, calls: count), message: message, site: expectation.site)
        }
        let unexpected = calls.enumerated().filter { _, input in
            !expected.contains { expectation in expectation.matches(input) }
        }.map { index, input in
            let message = "unexpected call with \(String(describing: input))"
            return VerificationProblem(id: .unexpected(index), message: message, site: nil)
        }
        return missed + unexpected
    }
}

// Constraint: `Input: Equatable`, because the expectation matches a call by equality.
extension Ledger where Input: Equatable {
    /// Expects `count` calls with `input`, set at `site`, named by `input` in a report: the input
    /// form of each spy's `expect`.
    func expect(_ count: CallCount, of input: Input, site: ExpectationSite?) {
        let description = String(describing: input)
        let matches: (Input) -> Bool = { recorded in recorded == input }
        expect(Expectation(matches: matches, count: count, description: description, site: site))
    }
}

extension Ledger where Input: Sendable {
    /// The oldest call not yet handed out, waiting up to `seconds` for one; `nil` when none
    /// comes in time.
    func nextCall(within seconds: Double) async -> Input? {
        let delivery = Delivery<Input>()
        let key: Int? = synchronized {
            if handedOut < recordedCalls.count {
                _ = delivery.deliver(recordedCalls[handedOut])
                handedOut += 1
                return nil
            }
            let key = newWatcherKey()
            watchers[key] = { [unowned self] _ in
                self.handOutNext(to: delivery, key: key)
            }
            return key
        }
        if key != nil {
            delivery.expire(after: seconds)
        }
        return await delivery.value()
    }

    /// Hands the oldest call not yet handed out to `delivery` and stops watching, unless another
    /// wait took that call first. A call that comes after the wait's time is up stays for the
    /// next wait.
    private func handOutNext(to delivery: Delivery<Input>, key: Int) {
        synchronized {
            if handedOut < recordedCalls.count, watchers.removeValue(forKey: key) != nil,
                delivery.deliver(recordedCalls[handedOut])
            {
                handedOut += 1
            }
        }
    }
}

extension Ledger: @unchecked Sendable where Input: Sendable, Output: Sendable { }

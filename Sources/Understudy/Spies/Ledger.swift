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
    /// A held call: runs in the caller's isolation, takes the call's input, waits until the test
    /// resumes the call, and gives the answer the test chose, or `nil` for the scripted one.
    typealias Hold = (isolated (any Actor)?, Input) async -> Output?

    /// Guards every stored value below.
    private let lock: NSLock

    /// Every input, oldest first. `var` because each call adds one; only ``record(_:)`` adds.
    private var recordedCalls: [Input]

    /// The answer for every call once the queue is empty. `var` because a test can replace it;
    /// only ``answerEveryCall(with:)`` changes it.
    private var standingAnswer: StandingAnswer

    /// Forgets the feeds of a spy that answers with them, and gives what finishes them. ``reset()``
    /// calls it under the lock, with the calls, so a call made during a reset keeps its feed, and
    /// runs what it gives outside the lock.
    private let forgetFeeds: () -> () -> Void

    /// Answers by argument, oldest first, in front of the queued and standing answers: a call
    /// gets the newest one that matches it. `var` because a test adds rules; only
    /// ``answer(_:whenCallMatches:)`` adds, and ``answerEveryCall(with:)`` drops them.
    private var rules: [Rule]

    /// Whether ``rules`` holds any, kept beside it because a call reads it first: in a debug build,
    /// asking a generic array whether it is empty costs a call about a third more. `var` because
    /// it follows ``rules``; only ``answer(_:whenCallMatches:)`` and ``answerEveryCall(with:)``
    /// change it.
    private var hasRules: Bool

    /// The standing answer as a closure, when every call may run it at once, or `nil` when a call
    /// has more to do. `var` because it follows ``standingAnswer``;
    /// only ``answerEveryCall(with:)`` changes it.
    private var standingOutput: ((Input) -> Output)?

    /// ``standingOutput`` while it answers the next call: with no rule, no queued answer and no
    /// watcher. A call it answers takes a short way past ``Answer``: a debug build looks up a
    /// generic enum's type each time it copies one, which is most of what the long way costs.
    /// `var` because it follows what it is worked out from; only ``refreshShortWays()`` changes it.
    private var plainOutput: ((Input) -> Output)?

    /// Whether a queued answer goes to the next call with no rule to ask and no watcher to run,
    /// which takes a short way too.
    /// `var` because it follows them; only ``refreshShortWays()`` changes it.
    private var nextIsQueued: Bool

    /// One-off answers in front of the standing one, next first. `var` because each call takes
    /// one; only ``record(_:)`` and the two `answer…` functions change it.
    private var queuedAnswers: [Output]

    /// What runs on each later call, outside the lock. `var` because watchers come and go; only
    /// ``watch(_:)`` and the waiting code change it.
    private var watchers: CallWatchers<Input>

    /// How many calls ``nextCall(within:)`` has handed out, oldest first. `var` because each
    /// handed-out call moves it on.
    private var handedOut: Int

    /// Calls the test holds, next first: each takes one call's input, and gives the answer the test
    /// chose once it resumes the call. `var` because each held call takes one; only
    /// ``holdNextCall(_:)`` adds.
    private var holds: [Hold]

    /// What the test expects, in the order it said so. `var` because each expectation adds one.
    private var expectations: [Expectation]

    /// Whether the spy is strict: set once the test expects anything, even no calls at all. `var`
    /// because ``expect(_:)`` and ``expectNoCalls()`` set it, and ``reset()`` clears it.
    private var isStrict: Bool

    /// The identity of each problem ``verify(sourceLocation:)`` has reported, so
    /// `.verifiesMocks` reports only the rest. `var` because each report adds its problems; only
    /// ``reportProblems()`` adds, and ``reset()`` clears.
    private var reported: Set<VerificationProblem.Identity>

    /// Every input, oldest first.
    var calls: [Input] {
        synchronized {
            recordedCalls
        }
    }

    /// Creates a ledger with no calls and a standing answer, which runs `forgetFeeds` on each
    /// reset.
    init(standing: StandingAnswer, forgetFeeds: @escaping () -> () -> Void) {
        lock = NSLock()
        recordedCalls = []
        rules = []
        hasRules = false
        queuedAnswers = []
        watchers = CallWatchers()
        handedOut = 0
        holds = []
        expectations = []
        isStrict = false
        reported = []
        standingAnswer = standing
        standingOutput = standing.output
        plainOutput = standingOutput
        nextIsQueued = false
        self.forgetFeeds = forgetFeeds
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
    /// call the spy again.
    ///
    /// Takes the lock itself, not through ``synchronized(_:)``, because every call to a spy comes
    /// through here or ``recordScripted(_:)``, and the closure costs a debug build about a quarter
    /// of the call. An async function can't take an `NSLock` directly, so
    /// ``recordHolding(_:isolation:)`` still uses it.
    func record(_ input: Input) -> Output {
        lock.lock()
        guard !nextIsQueued else {
            return recordTakingQueued(input)
        }
        guard let plainOutput else {
            return resolve(recordForAnswer(input), for: input)
        }
        recordedCalls.append(input)
        lock.unlock()
        return plainOutput(input)
    }

    /// Keeps `input` like ``record(_:)``, and gives `nil` for a call the double passes on.
    func recordScripted(_ input: Input) -> Output? {
        lock.lock()
        guard !nextIsQueued else {
            return recordTakingQueued(input)
        }
        guard let plainOutput else {
            return scripted(recordForAnswer(input), for: input)
        }
        recordedCalls.append(input)
        lock.unlock()
        return plainOutput(input)
    }

    /// Keeps `input` and gives the next queued answer. Called under the lock, which it lets go.
    private func recordTakingQueued(_ input: Input) -> Output {
        recordedCalls.append(input)
        let answer = takeQueuedAnswer()
        lock.unlock()
        return answer
    }

    /// Keeps `input`, runs the watchers on it, and gives the call's answer, not resolved yet.
    /// Called under the lock, which it lets go. A spy with no rules takes the lock no second time.
    private func recordForAnswer(_ input: Input) -> Answer {
        guard !hasRules else {
            let scriptedRules = rules
            lock.unlock()
            let call = recordMatching(input, by: scriptedRules, holding: false)
            for watch in call.watching {
                watch(input)
            }
            return call.answer
        }
        recordedCalls.append(input)
        let answer = nextAnswer()
        let watching = watchers.forOneCall()
        lock.unlock()
        for watch in watching {
            watch(input)
        }
        return answer
    }

    /// Records an async call with `input`, which takes the next hold, and runs the watchers.
    func recordHoldingCall(_ input: Input) -> RecordedCall {
        let (recordedAtOnce, scriptedRules) = synchronized { () -> (RecordedCall?, [Rule]) in
            hasRules ? (nil, rules) : (recordCall(input, matching: nil, holding: true), [])
        }
        let call = recordedAtOnce ?? recordMatching(input, by: scriptedRules, holding: true)
        for watch in call.watching {
            watch(input)
        }
        return call
    }

    /// Records a call with `input` under the newest rule that matches it, for a call that may
    /// change its input.
    func recordMatching(_ input: Input, holding: Bool) -> RecordedCall {
        recordMatching(input, by: synchronized { rules }, holding: holding)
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
        return RecordedCall(answer: answer, watching: watchers.forOneCall(), hold: hold)
    }

    /// The next queued answer, or else the standing one, with a new stream made for a call that
    /// gets one. Called under the lock.
    private func nextAnswer() -> Answer {
        guard queuedAnswers.isEmpty else {
            return Answer.value(takeQueuedAnswer())
        }
        return standingAnswer.answerForNextCall()
    }

    /// Takes the next queued answer. Called under the lock, with an answer queued.
    private func takeQueuedAnswer() -> Output {
        let answer = queuedAnswers.removeFirst()
        if queuedAnswers.isEmpty {
            refreshShortWays()
        }
        return answer
    }

    /// Works out ``plainOutput`` and ``nextIsQueued`` again, after a change to the rules, the
    /// watchers or the answers. Called under the lock.
    private func refreshShortWays() {
        let isClear = !hasRules && watchers.isEmpty
        nextIsQueued = isClear && !queuedAnswers.isEmpty
        plainOutput = isClear && !nextIsQueued ? standingOutput : nil
    }

    /// Answers every later call with `answer`, dropping any rules and queued answers.
    func answerEveryCall(with answer: Answer) {
        synchronized {
            standingAnswer = .scripted(answer)
            standingOutput = standingAnswer.output
            rules.removeAll()
            hasRules = false
            queuedAnswers.removeAll()
            refreshShortWays()
        }
    }

    /// Answers every later call that `matches` accepts with `answer`, in front of the rules
    /// before it, the queued answers and the standing one.
    func answer(_ answer: Output, whenCallMatches matches: @escaping (Input) -> Bool) {
        synchronized {
            rules.append(Rule(matches: matches, answer: answer))
            hasRules = true
            refreshShortWays()
        }
    }

    /// Answers the next calls with `answers`, once each and in order, replacing any queued ones.
    func answerNextCalls(with answers: [Output]) {
        synchronized {
            queuedAnswers = answers
            refreshShortWays()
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
            let key = watchers.add { _ in watch }
            refreshShortWays()
            return key
        }
    }

    /// Forgets every call, what ``nextCall(within:)`` handed out, and every expectation, and keeps
    /// the answers, the rules, the held calls and the watchers. Then finishes the spy's feeds.
    func reset() {
        let finishFeeds = synchronized {
            recordedCalls.removeAll()
            handedOut = 0
            expectations.removeAll()
            isStrict = false
            reported.removeAll()
            return forgetFeeds()
        }
        finishFeeds()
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

    /// Makes the spy strict with no expectations, so any call is unexpected, and lists the spy
    /// with `.verifiesMocks` when the test runs with it.
    func expectNoCalls() {
        synchronized { isStrict = true }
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
        let alreadyReported = synchronized { reported }
        return problems().filter { problem in !alreadyReported.contains(problem.id) }
    }

    /// Every expectation not met and every call nobody expected, each with the `expect` it is
    /// about. Empty when the spy isn't strict.
    private func problems() -> [VerificationProblem] {
        let (calls, expected, strict) = synchronized {
            (recordedCalls, expectations, isStrict)
        }
        return strict ? Self.problems(in: calls, expecting: expected) : []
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
            let key = watchers.add { key in
                { [unowned self] _ in self.handOutNext(to: delivery, key: key) }
            }
            refreshShortWays()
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
            if handedOut < recordedCalls.count, watchers.remove(key),
                delivery.deliver(recordedCalls[handedOut])
            {
                handedOut += 1
            }
            refreshShortWays()
        }
    }
}

extension Ledger: @unchecked Sendable where Input: Sendable, Output: Sendable { }

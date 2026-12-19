//
//  RethrowsSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double of a `rethrows` function behaves once the compiler builds it: it records
/// the arguments that aren't throwing closures and answers as scripted, and never calls a closure,
/// so it never throws.
@Suite("Generated doubles of rethrows functions")
struct RethrowsSpyTests {
    @Test("A rethrows spy records the other arguments and gives the scripted answer")
    func rethrowsSpyRecordsAndAnswers() {
        let protocolBatch = BatchSpy(withTransaction: 3)
        let classBatch = SpyBatch(withTransaction: 4)

        // No `try`: the closures don't throw, so neither does the call.
        let protocolCount = protocolBatch.withTransaction(named: "import") { }
        let classCount = classBatch.withTransaction(named: "export") { }

        let expectedProtocolNames = ["import"]
        let expectedClassNames = ["export"]
        #expect(protocolCount == 3)
        #expect(classCount == 4)
        #expect(protocolBatch.withTransactionSpy.calls == expectedProtocolNames)
        #expect(classBatch.withTransactionSpy.calls == expectedClassNames)
    }

    @Test("A rethrows spy never calls the closure, so a throwing one throws nothing")
    func rethrowsSpyNeverCallsTheClosure() throws {
        let protocolBatch = BatchSpy(withTransaction: 0)
        let classBatch = SpyBatch(withTransaction: 0)

        _ = try protocolBatch.withTransaction(named: "import") {
            Issue.record("the spy called the closure")
            throw BatchError.aborted
        }
        try classBatch.each { _ in
            Issue.record("the spy called the closure")
            throw BatchError.aborted
        }

        #expect(protocolBatch.withTransactionSpy.callCount == 1)
        #expect(classBatch.eachSpy.callCount == 1)
    }

    @Test("A rethrows spy answers a generic, async or optional-closure requirement as scripted")
    func rethrowsSpyAnswersEveryShape() async {
        let classBatch = SpyBatch(withTransaction: 0)
        let expectedTitles = ["first", "second"]
        classBatch.mapSpy.willReturn(expectedTitles)

        let titles: [String] = classBatch.map { item in item.uppercased() }
        let flushed = await classBatch.flush(limit: 2) { count in
            Issue.record("the spy called the closure with \(count)")
        }
        classBatch.finish(then: nil)

        let expectedLimits = [2]
        #expect(titles == expectedTitles)
        #expect(flushed == 0)
        #expect(classBatch.flushSpy.calls == expectedLimits)
        #expect(classBatch.finishSpy.callCount == 1)
    }

    @Test("An actor protocol's rethrows requirement is spied through the actor")
    func rethrowsInAnActorSpy() async {
        let chronicle = ChronicleSpy()

        await chronicle.write("opened") {
            Issue.record("the spy called the closure")
        }

        let expectedEntries = ["opened"]
        #expect(chronicle.writeSpy.calls == expectedEntries)
    }

    @Test("An actor's @Spied rethrows function records the other arguments and gives the scripted answer")
    func rethrowsInAnActorDouble() async throws {
        let diary = SpyDiary(append: 5)

        let position = try await diary.append("closed") {
            Issue.record("the spy called the closure")
            throw BatchError.aborted
        }

        let expectedEntries = ["closed"]
        #expect(position == 5)
        #expect(diary.appendSpy.calls == expectedEntries)
    }

    @Test("A rethrows spy with two throwing closures records only the other arguments and calls neither")
    func rethrowsSpyWithTwoClosures() throws {
        let classBatch = SpyBatch(withTransaction: 0)

        try classBatch.retry(times: 3) {
            Issue.record("the spy called the attempt")
            throw BatchError.aborted
        } recover: { _ in
            Issue.record("the spy called the recovery")
        }

        let expectedTimes = [3]
        #expect(classBatch.retrySpy.calls == expectedTimes)
    }

    @Test("Rethrows overloads that differ only in a closure's label each get their own spy")
    func rethrowsOverloadsByLabel() {
        let protocolBatch = BatchSpy(withTransaction: 0)
        let classBatch = SpyBatch(withTransaction: 0)

        protocolBatch.undo(first: { }, times: 1)
        classBatch.undo(second: { }, times: 2)
        classBatch.undo(second: { }, times: 3)

        let expectedProtocolTimes = [1]
        let expectedClassTimes = [2, 3]
        #expect(protocolBatch.undoFirstTimesSpy.calls == expectedProtocolTimes)
        #expect(protocolBatch.undoSecondTimesSpy.callCount == 0)
        #expect(classBatch.undoFirstTimesSpy.callCount == 0)
        #expect(classBatch.undoSecondTimesSpy.calls == expectedClassTimes)
    }

    @Test("A rethrows spy keeps an escaping closure that doesn't throw, and calls neither closure")
    func rethrowsSpyKeepsAnEscapingClosure() {
        let classBatch = SpyBatch(withTransaction: 0)

        classBatch.schedule {
            Issue.record("the spy called the work")
        } then: {
            Issue.record("the spy called the completion")
        }

        #expect(classBatch.scheduleSpy.callCount == 1)
    }

    @Test("Rethrows overloads whose closure labels join the same way each get their own spy")
    func rethrowsOverloadsWithJoinedLabels() {
        let classBatch = SpyBatch(withTransaction: 0)

        classBatch.relay(first_second: { }, third: { }, times: 1)
        classBatch.relay(first: { }, second_third: { }, times: 2)
        classBatch.relay(first: { }, second_third: { }, times: 3)

        let expectedJoinedFirst = [1]
        let expectedJoinedSecond = [2, 3]
        #expect(classBatch.relayFirst_secondThirdTimesSpy.calls == expectedJoinedFirst)
        #expect(classBatch.relayFirstSecond_thirdTimesSpy.calls == expectedJoinedSecond)
    }

    @Test("A rethrows overload whose closure label is a keyword in backticks gets its own spy")
    func rethrowsSpyWithAKeywordLabel() {
        let classBatch = SpyBatch(withTransaction: 0)

        classBatch.rerun(default: { Issue.record("the spy called the step") }, times: 4)

        let expectedTimes = [4]
        #expect(classBatch.rerunDefaultTimesSpy.calls == expectedTimes)
        #expect(classBatch.rerunAgainTimesSpy.callCount == 0)
    }

    @Test("Rethrows overloads whose labels differ only in order each get their own spy")
    func rethrowsOverloadsByLabelOrder() {
        let classBatch = SpyBatch(withTransaction: 0)

        classBatch.pace(first: { }, times: 1, limit: 2)
        classBatch.pace(times: 3, first: { }, limit: 4)

        #expect(classBatch.paceFirstTimesLimitSpy.callCount == 1)
        #expect(classBatch.paceTimesFirstLimitSpy.callCount == 1)
    }

    @Test("A rethrows spy drops closures written as Optional or Swift.Optional, in backticks too, and calls none")
    func rethrowsSpyWithLongOptionalSpellings() {
        let classBatch = SpyBatch(withTransaction: 0)

        let sizes = [1, 2]
        classBatch.close(
            { Issue.record("the spy called the body") },
            sizes: sizes,
            code: 7,
            after: { Issue.record("the spy called the follow-up") },
            finally: { Issue.record("the spy called the last step") }
        )

        #expect(classBatch.closeSpy.callCount == 1)
        #expect(classBatch.closeSpy.calls.first?.sizes == sizes)
        #expect(classBatch.closeSpy.calls.first?.code == 7)
    }

    @Test("A rethrows spy drops a closure written with !, records an optional one behind an alias, calls neither")
    func rethrowsSpyKeepsANamedOptionalClosure() throws {
        let classBatch = SpyBatch(withTransaction: 0)

        classBatch.notify(
            { Issue.record("the spy called the body") },
            done: { Issue.record("the spy called the follow-up") }
        )

        #expect(classBatch.notifySpy.callCount == 1)
        let recorded = try #require(classBatch.notifySpy.calls.first)
        #expect(recorded != nil)
    }

    @Test("A rethrows spy records a closure that throws Never and a value written with !, and calls neither closure")
    func rethrowsSpyRecordsANeverThrowingClosure() async throws {
        let classBatch = SpyBatch(withTransaction: 0)

        // The follow-up runs once: when the test calls the recorded closure, never from the spy.
        try await confirmation("the recorded follow-up runs", expectedCount: 1) { followUpRan in
            classBatch.signal(
                { Issue.record("the spy called the work") },
                after: { followUpRan() },
                note: "done"
            )

            #expect(classBatch.signalSpy.callCount == 1)
            let recorded = try #require(classBatch.signalSpy.calls.first)
            #expect(recorded.note == "done")
            recorded.done()
        }
    }

    @Test("A rethrows spy records closures that throw Never in backticks or parentheses, and calls none")
    func rethrowsSpyRecordsBacktickedNeverClosures() async throws {
        let classBatch = SpyBatch(withTransaction: 0)

        // Each follow-up runs once: when the test calls the recorded closure, never from the spy.
        try await confirmation("the recorded follow-ups run", expectedCount: 3) { followUpRan in
            classBatch.settle(
                { Issue.record("the spy called the work") },
                after: { followUpRan() },
                finally: { followUpRan() },
                then: { followUpRan() }
            )

            #expect(classBatch.settleSpy.callCount == 1)
            let recorded = try #require(classBatch.settleSpy.calls.first)
            recorded.done()
            recorded.last()
            recorded.next()
        }
    }

    @Test("A rethrows spy of a keyword name in backticks, or of a ! answer, generic too, records calls and answers")
    func rethrowsSpyWithAKeywordNameAndAnUnwrappedAnswer() {
        let protocolBatch = BatchSpy(withTransaction: 0)
        let classBatch = SpyBatch(withTransaction: 0)
        protocolBatch.labelSpy.willReturn("protocol")
        classBatch.labelSpy.willReturn("class")
        protocolBatch.pickSpy.willReturn(3)
        classBatch.pickSpy.willReturn(4)

        protocolBatch.repeat { Issue.record("the protocol spy called the work") }
        classBatch.repeat { Issue.record("the class spy called the work") }
        let protocolLabel: String? = protocolBatch.label { Issue.record("the protocol spy called the work") }
        let classLabel: String? = classBatch.label { Issue.record("the class spy called the work") }
        let protocolPick: Int? = protocolBatch.pick { Issue.record("the protocol spy called the work") }
        let classPick: Int? = classBatch.pick { Issue.record("the class spy called the work") }
        let protocolMissing: String? = protocolBatch.pick { Issue.record("the protocol spy called the work") }

        #expect(protocolBatch.repeatSpy.callCount == 1)
        #expect(classBatch.repeatSpy.callCount == 1)
        #expect(protocolLabel == "protocol")
        #expect(classLabel == "class")
        #expect(protocolPick == 3)
        #expect(classPick == 4)
        #expect(protocolMissing == nil)
    }

    @Test("A rethrows spy records closures passed variadically, which escape, and calls none")
    func rethrowsSpyRecordsVariadicClosures() async throws {
        let protocolBatch = BatchSpy(withTransaction: 0)

        // Each step runs once: when the test calls the recorded closures, never from the spy.
        try await confirmation("the recorded steps run", expectedCount: 2) { stepRan in
            protocolBatch.chain({ Issue.record("the spy called the work") }, then: { stepRan() }, { stepRan() })

            #expect(protocolBatch.chainSpy.callCount == 1)
            let recorded = try #require(protocolBatch.chainSpy.calls.first)
            #expect(recorded.count == 2)
            for step in recorded {
                step()
            }
        }
    }

    @Test("A rethrows spy drops a closure that throws a generic named Never and never calls it")
    func rethrowsSpyWithAGenericNamedNever() throws {
        let classBatch = SpyBatch(withTransaction: 0)

        try classBatch.wait { () throws(BatchError) in
            Issue.record("the spy called the step")
            throw .aborted
        }

        #expect(classBatch.waitSpy.callCount == 1)
    }

    @Test("A protocol's rethrows spy records a value written with ! and a Never closure, and calls neither closure")
    func protocolRethrowsSpyRecordsANeverThrowingClosure() async throws {
        let protocolBatch = BatchSpy(withTransaction: 0)

        // The step runs once: when the test calls the recorded closure, never from the spy.
        try await confirmation("the recorded step runs", expectedCount: 1) { stepRan in
            protocolBatch.greet(
                "Ada",
                then: { stepRan() },
                { Issue.record("the spy called the work") }
            )

            #expect(protocolBatch.greetSpy.callCount == 1)
            let recorded = try #require(protocolBatch.greetSpy.calls.first)
            let recordedName: String? = recorded.name
            #expect(recordedName == "Ada")
            recorded.step()
        }
    }

    @Test("A rethrows spy drops a closure with a typed throw and never calls it")
    func rethrowsSpyWithATypedClosure() throws {
        let classBatch = SpyBatch(withTransaction: 0)

        try classBatch.guarded { () throws(BatchError) in
            Issue.record("the spy called the step")
            throw .aborted
        }

        #expect(classBatch.guardedSpy.callCount == 1)
    }
}

/// Why a batch stopped.
///
/// Conformances:
/// - `Error`, so a closure given to a batch can throw it.
private enum BatchError: Error {
    case aborted
}

/// A follow-up a batch is given by name, so the macros can't see that it is a closure that throws.
private typealias FollowUp = @Sendable () throws -> Void

/// Runs work in a named transaction, throwing only what that work throws.
@GenerateSpies
private protocol Batch {
    func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
    func undo(first step: () throws -> Void, times: Int) rethrows
    func undo(second step: () throws -> Void, times: Int) rethrows
    func `repeat`(_ work: () throws -> Void) rethrows
    func label(_ work: () throws -> Void) rethrows -> String!
    func pick<Value>(_ work: () throws -> Void) rethrows -> Value!
    func greet(
        _ name: String!,
        then step: @escaping () throws(Never) -> Void,
        _ work: () throws -> Void
    ) rethrows
    func chain(_ work: () throws -> Void, then steps: () -> Void...) rethrows
}

/// A batch with more shapes of `rethrows`, whose answers the test scripts.
private protocol DetailedBatch {
    func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
    func each(_ body: (String) throws -> Void) rethrows
    func map<Element>(_ transform: (String) throws -> Element) rethrows -> [Element]
    func flush(limit: Int, _ progress: @escaping @Sendable (Int) async throws -> Void) async rethrows -> Int
    func finish(then cleanup: (() throws -> Void)?) rethrows
    func retry(times: Int, _ attempt: () throws -> Void, recover: (any Error) throws -> Void) rethrows
    func guarded(_ step: () throws(BatchError) -> Void) rethrows
    func undo(first step: () throws -> Void, times: Int) rethrows
    func undo(second step: () throws -> Void, times: Int) rethrows
    func schedule(_ work: () throws -> Void, then done: @escaping @Sendable () -> Void) rethrows
    // Labels that join the same way with an underscore are this test's subject.
    // swift-format-ignore: AlwaysUseLowerCamelCase
    func relay(first_second step: () throws -> Void, third next: () throws -> Void, times: Int) rethrows
    // swift-format-ignore: AlwaysUseLowerCamelCase
    func relay(first step: () throws -> Void, second_third next: () throws -> Void, times: Int) rethrows
    func rerun(`default` step: () throws -> Void, times: Int) rethrows
    func rerun(again step: () throws -> Void, times: Int) rethrows
    func pace(first step: () throws -> Void, times: Int, limit: Int) rethrows
    func pace(times: Int, first step: () throws -> Void, limit: Int) rethrows
    // The long spellings of optional are this test's subject.
    // swiftlint:disable syntactic_sugar
    // swift-format-ignore: UseShorthandTypeNames
    func close(
        _ body: Optional<() throws -> Void>,
        sizes: [Int],
        code: Swift.Int,
        after: Swift.Optional<() throws -> Void>,
        finally: `Swift`.`Optional`<() throws -> Void>
    ) rethrows
    // swiftlint:enable syntactic_sugar
    func notify(_ body: (() throws -> Void)!, done: FollowUp?) rethrows
    func signal(
        _ work: () throws -> Void,
        after done: @escaping @Sendable () throws(Swift.Never) -> Void,
        note: String!
    ) rethrows
}

/// A batch whose answers the test scripts.
///
/// Conformances:
/// - `DetailedBatch`, so a test can pass it where a batch is expected.
@GenerateSpies
private final class SpyBatch: DetailedBatch {
    @Spied func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
    @Spied func each(_ body: (String) throws -> Void) rethrows
    @Spied func map<Element>(_ transform: (String) throws -> Element) rethrows -> [Element]
    @Spied func flush(limit: Int, _ progress: @escaping @Sendable (Int) async throws -> Void) async rethrows -> Int
    @Spied func finish(then cleanup: (() throws -> Void)?) rethrows
    @Spied func retry(times: Int, _ attempt: () throws -> Void, recover: (any Error) throws -> Void) rethrows
    @Spied func guarded(_ step: () throws(BatchError) -> Void) rethrows
    @Spied func undo(first step: () throws -> Void, times: Int) rethrows
    @Spied func undo(second step: () throws -> Void, times: Int) rethrows
    @Spied func schedule(_ work: () throws -> Void, then done: @escaping @Sendable () -> Void) rethrows
    // Labels that join the same way with an underscore are this test's subject.
    // swift-format-ignore: AlwaysUseLowerCamelCase
    @Spied func relay(first_second step: () throws -> Void, third next: () throws -> Void, times: Int) rethrows
    // swift-format-ignore: AlwaysUseLowerCamelCase
    @Spied func relay(first step: () throws -> Void, second_third next: () throws -> Void, times: Int) rethrows
    @Spied func rerun(`default` step: () throws -> Void, times: Int) rethrows
    @Spied func rerun(again step: () throws -> Void, times: Int) rethrows
    @Spied func pace(first step: () throws -> Void, times: Int, limit: Int) rethrows
    @Spied func pace(times: Int, first step: () throws -> Void, limit: Int) rethrows
    // The long spellings of optional are this test's subject.
    // swiftlint:disable syntactic_sugar
    // swift-format-ignore: UseShorthandTypeNames
    @Spied func close(
        _ body: Optional<() throws -> Void>,
        sizes: [Int],
        code: Swift.Int,
        after: Swift.Optional<() throws -> Void>,
        finally: `Swift`.`Optional`<() throws -> Void>
    ) rethrows
    // swiftlint:enable syntactic_sugar
    @Spied func notify(_ body: (() throws -> Void)!, done: FollowUp?) rethrows
    @Spied func signal(
        _ work: () throws -> Void,
        after done: @escaping @Sendable () throws(Swift.Never) -> Void,
        note: String!
    ) rethrows
    @Spied func `repeat`(_ work: () throws -> Void) rethrows
    @Spied func label(_ work: () throws -> Void) rethrows -> String!
    @Spied func pick<Value>(_ work: () throws -> Void) rethrows -> Value!
    // `Never` in backticks is this test's subject.
    @Spied func settle(
        _ work: () throws -> Void,
        after done: @escaping @Sendable () throws(`Never`) -> Void,
        finally last: @escaping @Sendable () throws(Swift.`Never`) -> Void,
        then next: @escaping @Sendable () throws((Never)) -> Void
    ) rethrows
    // A generic named like Swift's Never is this test's subject: the closure still throws.
    @Spied func wait<Never: Error>(_ step: () throws(Never) -> Void) rethrows
}

/// A diary whose answers the test scripts, an actor like the real one.
///
/// Conformances:
/// - `Diary`, so a test can pass it where a diary is expected.
@GenerateSpies
private actor SpyDiary: Diary {
    @Spied func append(_ entry: String, then body: @Sendable () throws -> Void) rethrows -> Int
}

/// Appends entries on its own actor, then runs the work given, throwing only what it throws.
///
/// Requirements:
/// - `Actor`, so entries are appended one at a time.
private protocol Diary: Actor {
    func append(_ entry: String, then body: @Sendable () throws -> Void) rethrows -> Int
}

/// Writes entries on its own actor, then runs the work given, throwing only what it throws.
///
/// Requirements:
/// - `Actor`, so entries are written one at a time and its spy is an actor.
@GenerateSpies
private protocol Chronicle: Actor {
    func write(_ entry: String, then body: @Sendable () throws -> Void) rethrows
}

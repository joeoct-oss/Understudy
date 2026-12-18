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

/// Runs work in a named transaction, throwing only what that work throws.
@GenerateSpies
private protocol Batch {
    func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
    func undo(first step: () throws -> Void, times: Int) rethrows
    func undo(second step: () throws -> Void, times: Int) rethrows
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

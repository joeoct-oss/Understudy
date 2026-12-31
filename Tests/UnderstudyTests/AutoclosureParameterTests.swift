//
//  AutoclosureParameterTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a double of a requirement that takes an `@autoclosure` argument behaves, written by the
/// macros in both forms: next to a protocol and on a class or an actor.
@Suite("Doubles of functions with autoclosure parameters")
struct AutoclosureParameterTests {
    private let log: LogSpy
    private let spyLog: SpyLog

    init() {
        log = LogSpy(pick: "scripted")
        spyLog = SpyLog(pick: "scripted")
    }

    @Test("The closure runs once per call, and the spy records its value")
    func autoclosureIsEvaluatedOnceAndRecorded() {
        for (logSpy, double) in [(log.logSpy, log as any Log), (spyLog.logSpy, spyLog)] {
            let counter = Spy<Void, String>(returning: "message")

            double.log(counter())
            double.log("other")

            let expectedMessages = ["message", "other"]
            #expect(counter.callCount == 1)
            #expect(logSpy.calls == expectedMessages)
        }
    }

    @Test("Among several arguments, the value is a field of the tuple, and an answer by argument reads it")
    func valueAnswersByArgument() {
        for (recordSpy, double) in [(log.recordSpy, log as any Log), (spyLog.recordSpy, spyLog)] {
            recordSpy.willReturn(true, when: { input in input.message.isEmpty && input.level == 2 })

            let empty = double.record("", level: 2)
            let full = double.record("full", level: 2)

            #expect(empty)
            #expect(!full)
            #expect(recordSpy.lastCall?.message == "full")
        }
    }

    @Test("A value that is itself a closure is kept, and a test can call it")
    func closureValueIsKept() {
        for (keepSpy, double) in [(log.keepSpy, log as any Log), (spyLog.keepSpy, spyLog)] {
            double.keep(makeSeven())

            #expect(keepSpy.lastCall?() == 7)
        }
    }

    @Test("A value whose closure type is a name is kept, with the type written out in the class")
    func namedClosureValueIsKept() {
        for (adoptSpy, double) in [(log.adoptSpy, log as any Log), (spyLog.adoptSpy, spyLog)] {
            double.adopt(makeSeven())

            #expect(adoptSpy.lastCall?() == 7)
        }
    }

    @Test("A throwing closure's error reaches the caller, and nothing is recorded")
    func throwingAutoclosureErrorIsPassedOn() throws {
        for (saveSpy, double) in [(log.saveSpy, log as any Log), (spyLog.saveSpy, spyLog)] {
            #expect(throws: LogError.full) {
                try double.save(fail())
            }
            #expect(!saveSpy.wasCalled)

            saveSpy.willReturn(3)
            let saved = try double.save(2)

            #expect(saved == 3)
            #expect(saveSpy.lastCall == 2)
        }
    }

    @Test("With typed throws, the closure's error and the scripted one both reach the caller as their type")
    func typedErrorsReachTheCaller() {
        for (parseSpy, double) in [(log.parseSpy, log as any Log), (spyLog.parseSpy, spyLog)] {
            parseSpy.willThrow(LogError.closed)

            #expect(throws: LogError.full) {
                try double.parse(fail())
            }
            #expect(throws: LogError.closed) {
                try double.parse(1)
            }
            #expect(parseSpy.callCount == 1)
        }
    }

    @Test("A closure's error type is its function's own, however many parentheses the function writes")
    func parenthesizedErrorIsTheSameType() throws {
        for (validateSpy, double) in [(log.validateSpy, log as any Log), (spyLog.validateSpy, spyLog)] {
            #expect(throws: LogError.full) {
                try double.validate(fail())
            }
            try double.validate(3)

            let expectedCalls = [3]
            #expect(validateSpy.calls == expectedCalls)
        }
    }

    @Test("A rethrows function throws only what its autoclosure throws, and never calls its other closures")
    func rethrowsPassesTheAutoclosureErrorOn() throws {
        for (checkSpy, attemptSpy, double) in [
            (log.checkSpy, log.attemptSpy, log as any Log), (spyLog.checkSpy, spyLog.attemptSpy, spyLog),
        ] {
            double.check(1)
            #expect(throws: LogError.full) {
                try double.check(fail())
            }
            #expect(throws: LogError.full) {
                try double.attempt({ Issue.record("the spy called the closure") }, fail())
            }
            try double.attempt({ throw LogError.closed }, 5)

            #expect(checkSpy.callCount == 1)
            #expect(attemptSpy.callCount == 1)
            #expect(attemptSpy.lastCall == 5)
        }
    }

    @Test("An async function evaluates its closure, an async one too, and records the value")
    func asyncAutoclosureIsAwaited() async throws {
        for (sendSpy, fetchSpy, double) in [
            (log.sendSpy, log.fetchSpy, log as any Log), (spyLog.sendSpy, spyLog.fetchSpy, spyLog),
        ] {
            fetchSpy.willAnswer { input in input.value + input.page }

            await double.send(4)
            let page = try await double.fetch(await laterSeven(), page: 1)
            await #expect(throws: LogError.full) {
                try await double.fetch(try fail(), page: 1)
            }

            #expect(sendSpy.lastCall == 4)
            #expect(page == 8)
            #expect(fetchSpy.callCount == 1)
        }
    }

    @Test("Next to an inout argument, the answer reads the value and changes the argument")
    func autoclosureNextToInout() {
        for (appendSpy, double) in [(log.appendSpy, log as any Log), (spyLog.appendSpy, spyLog)] {
            appendSpy.willAnswerChanging { input in input.text += input.suffix }
            // `var` because the call takes it `inout`.
            var text = "one"

            double.append(&text, " two")

            #expect(text == "one two")
        }
    }

    @Test("A generic closure's value is recorded erased, and the answer comes back as the caller's type")
    func genericValueIsRecordedErased() {
        for (pickSpy, double) in [(log.pickSpy, log as any Log), (spyLog.pickSpy, spyLog)] {
            let picked = double.pick("value", or: ["first", "second"])

            #expect(picked == "scripted")
            #expect(pickSpy.lastCall?.value as? String == "value")
            #expect(pickSpy.lastCall?.other.count == 2)
        }
    }

    @Test("A static function's spy records the closure's value")
    func staticAutoclosureIsRecorded() async throws {
        try await LogSpy.withFreshSpies {
            LogSpy.note("static")
            #expect(LogSpy.noteSpy.lastCall == "static")
        }
        try await SpyLog.withFreshSpies {
            SpyLog.note("static")
            #expect(SpyLog.noteSpy.lastCall == "static")
        }
    }

    @Test("A child protocol's spy records the value on its parent's spy")
    func forwardedAutoclosureIsRecorded() {
        let child = AuditLogSpy(log: log)

        child.log("forwarded")

        #expect(log.logSpy.lastCall == "forwarded")
    }

    @Test("An actor's spy records the closure's value")
    func actorRecordsTheValue() async {
        let diary = DiarySpy()
        let spyDiary = SpyDiary()

        await diary.write("entry")
        await spyDiary.write("entry")

        #expect(diary.writeSpy.lastCall == "entry")
        #expect(spyDiary.writeSpy.lastCall == "entry")
    }

    @Test("An init's spy records the closure's value, and passes its error on with nothing recorded")
    func initRecordsTheValue() async throws {
        try await ReportSpy.withFreshSpies {
            _ = ReportSpy(title: "plain")
            #expect(throws: LogError.full) {
                try ReportSpy(checking: failText())
            }
            ReportSpy.initLoadingPageSpy.willReturn(false)
            let failed = try await ReportSpy(loading: "loaded", page: 2)

            #expect(ReportSpy.initTitleSpy.lastCall == "plain")
            #expect(!ReportSpy.initCheckingSpy.wasCalled)
            #expect(ReportSpy.initLoadingPageSpy.lastCall?.title == "loaded")
            #expect(failed == nil)
        }
    }
}

/// Apart from ``AutoclosureParameterTests``, whose doubles can't be sent to the main actor.
@Suite("Main-actor doubles of functions with autoclosure parameters")
struct MainActorAutoclosureParameterTests {
    @MainActor
    @Test("A main-actor double's spy records the closure's value")
    func mainActorDoubleRecordsTheValue() {
        let headline = HeadlineSpy()

        headline.show("hello")

        #expect(headline.showSpy.lastCall == "hello")
    }
}

/// Throws ``LogError/full``, in place of a number.
private func fail() throws(LogError) -> Int {
    throw LogError.full
}

/// Throws ``LogError/full``, in place of a text.
private func failText() throws(LogError) -> String {
    throw LogError.full
}

/// A closure that gives 7.
private func makeSeven() -> @Sendable () -> Int {
    { 7 }
}

/// 7, from an async function.
private func laterSeven() async -> Int {
    7
}

/// A closure type behind a name, which the macros can't tell from any other type.
private typealias Maker = @Sendable () -> Int

private enum LogError: Error {
    case full
    case closed
}

@GenerateSpies
private protocol Log {
    static func note(_ text: @autoclosure () -> String)
    func log(_ message: @autoclosure () -> String)
    func record(_ message: @autoclosure () -> String, level: Int) -> Bool
    func keep(_ make: @autoclosure @escaping () -> @Sendable () -> Int)
    func adopt(_ make: @autoclosure () -> Maker)
    func save(_ value: @autoclosure () throws -> Int) throws -> Int
    func parse(_ value: @autoclosure () throws(LogError) -> Int) throws(LogError)
    func validate(_ level: @autoclosure () throws(LogError) -> Int) throws((LogError))
    func check(_ value: @autoclosure () throws -> Int) rethrows
    func attempt(_ work: () throws -> Void, _ value: @autoclosure () throws -> Int) rethrows
    func send(_ value: @autoclosure (() -> Int)) async
    func fetch(_ value: @autoclosure () async throws -> Int, page: Int) async throws -> Int
    func append(_ text: inout String, _ suffix: @autoclosure () -> String)
    func pick<Value>(_ value: @autoclosure () -> Value, or other: @autoclosure () -> [Value]) -> Value
}

@GenerateSpies
private final class SpyLog: Log {
    @Spied static func note(_ text: @autoclosure () -> String)
    @Spied func log(_ message: @autoclosure () -> String)
    @Spied func record(_ message: @autoclosure () -> String, level: Int) -> Bool
    @Spied func keep(_ make: @autoclosure @escaping () -> @Sendable () -> Int)
    @Spied func adopt(_ make: @autoclosure () -> @Sendable () -> Int)
    @Spied func save(_ value: @autoclosure () throws -> Int) throws -> Int
    @Spied func parse(_ value: @autoclosure () throws(LogError) -> Int) throws(LogError)
    @Spied func validate(_ level: @autoclosure () throws(LogError) -> Int) throws((LogError))
    @Spied func check(_ value: @autoclosure () throws -> Int) rethrows
    @Spied func attempt(_ work: () throws -> Void, _ value: @autoclosure () throws -> Int) rethrows
    @Spied func send(_ value: @autoclosure (() -> Int)) async
    @Spied func fetch(_ value: @autoclosure () async throws -> Int, page: Int) async throws -> Int
    @Spied func append(_ text: inout String, _ suffix: @autoclosure () -> String)
    @Spied func pick<Value>(_ value: @autoclosure () -> Value, or other: @autoclosure () -> [Value]) -> Value
}

@GenerateSpies
private protocol AuditLog: Log {
    func close()
}

@GenerateSpies
private protocol Diary: Actor {
    func write(_ text: @autoclosure () -> String)
}

@GenerateSpies
private actor SpyDiary: Diary {
    @Spied func write(_ text: @autoclosure () -> String)
}

@MainActor
@GenerateSpies
private protocol Headline {
    func show(_ text: @autoclosure () -> String)
}

@GenerateSpies
private protocol Report {
    init(title: @autoclosure () -> String)
    init(checking title: @autoclosure () throws(LogError) -> String) throws(LogError)
    init?(loading title: @autoclosure () async throws -> String, page: Int) async throws
}

// Swift 6.0 and 6.1 can't declare a protocol requirement that throws its generic parameter.
#if compiler(>=6.2)
    extension AutoclosureParameterTests {
        @Test("A closure throws the generic error its function throws, even one named Error")
        func genericErrorReachesTheCaller() throws {
            let altimeter = AltimeterSpy()
            let spyAltimeter = SpyAltimeter()
            for (readSpy, double) in [
                (altimeter.readSpy, altimeter as any Altimeter), (spyAltimeter.readSpy, spyAltimeter),
            ] {
                #expect(throws: LogError.full) {
                    try double.read(fail(), as: LogError.self)
                }
                try double.read(4, as: LogError.self)

                #expect(readSpy.callCount == 1)
                #expect(readSpy.lastCall?.level == 4)
            }
        }
    }

    @GenerateSpies
    private protocol Altimeter {
        func read<Error: Swift.Error>(_ level: @autoclosure () throws(Error) -> Int, as failure: Error.Type)
            throws(Error)
    }

    @GenerateSpies
    private final class SpyAltimeter: Altimeter {
        @Spied func read<Error: Swift.Error>(
            _ level: @autoclosure () throws(Error) -> Int,
            as failure: Error.Type
        ) throws(Error)
    }
#endif

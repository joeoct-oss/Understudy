//
//  GenericTupleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// Doubles of functions that take or return a tuple with their generic parameter in it: the spy
/// records each part on its own, and the caller gets back a tuple of its own types.
@Suite("Doubles of functions with a tuple that holds a generic parameter")
struct GenericTupleTests {
    // Exit tests exist from Swift 6.2, on the platforms that can start a process. The Swift 5
    // language mode, which `swift(>=)` reads as 5, can't pass the key path below as `Sendable`.
    #if swift(>=6.2) && (os(macOS) || os(Linux))
        /// What the exit tests read of the process they start.
        private static let standardError: [any PartialKeyPath<ExitTest.Result> & Sendable] = [\.standardErrorContent]
    #endif

    @Test("A tuple argument is recorded with every part, under its label")
    func tupleWithGenericPartIsRecorded() {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (pairSpy, rankSpy, double) in [
            (board.pairSpy, board.rankSpy, board as any Board), (spyBoard.pairSpy, spyBoard.rankSpy, spyBoard),
        ] {
            double.pair(("Ada", 3))
            _ = double.rank((item: "Ada", score: 7))

            #expect(pairSpy.lastCall?.0 as? String == "Ada")
            #expect(pairSpy.lastCall?.1 == 3)
            #expect(rankSpy.lastCall?.item as? String == "Ada")
            #expect(rankSpy.lastCall?.score == 7)
        }
    }

    @Test("A scripted tuple comes back as the caller's types, and an optional one can be nil")
    func tupleReturnIsCastBack() async throws {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (bestSpy, double) in [(board.bestSpy, board as any Board), (spyBoard.bestSpy, spyBoard)] {
            let ranked = double.rank((item: "Ada", score: 7))
            let missing: (key: Int, item: String)? = try await double.best(for: 1)
            bestSpy.willReturn((key: 1, item: "Grace"))
            let best: (key: Int, item: String)? = try await double.best(for: 1)

            #expect(ranked.item == "first")
            #expect(ranked.score == 1)
            #expect(missing == nil)
            #expect(best?.key == 1)
            #expect(best?.item == "Grace")
        }
    }

    @Test("A tuple an autoclosure gives is evaluated once and recorded")
    func autoclosureTupleIsRecorded() {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (noteSpy, double) in [(board.noteSpy, board as any Board), (spyBoard.noteSpy, spyBoard)] {
            // `var` because the function below counts each time it runs.
            var evaluations = 0

            func entry() -> (String, count: Int) {
                evaluations += 1
                return ("Ada", count: evaluations)
            }

            double.note(entry())

            #expect(evaluations == 1)
            #expect(noteSpy.lastCall?.0 as? String == "Ada")
            #expect(noteSpy.lastCall?.count == 1)
        }
    }

    @Test("A tuple inside a container, or holding one, is recorded and answered as the caller's types")
    func tuplesInContainersAreRecordedAndAnswered() throws {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (sortSpy, double) in [(board.sortSpy, board as any Board), (spyBoard.sortSpy, spyBoard)] {
            let answers: [any Hashable] = [1, 2]
            let scripted: [String: (any Hashable, [any Hashable])] = ["all": (3, answers)]
            sortSpy.willReturn(scripted)
            let rows = [(item: 4, score: 1), (item: 5, score: 2)]
            let numbers = [6, 7]
            let unique: Set = [8]

            let sorted = double.sort(rows, last: ((nil, numbers), kind: Int.self), named: .success((9, unique)))

            let expectedAnswers = [1, 2]
            #expect(sorted["all"]?.0 == 3)
            #expect(sorted["all"]?.1 == expectedAnswers)
            let call = try #require(sortSpy.lastCall)
            #expect(call.rows.count == 2)
            #expect(call.rows.last?.item as? Int == 5)
            #expect(call.rows.last?.score == 2)
            let last = try #require(call.last)
            #expect(last.0.0 == nil)
            #expect(last.0.1 as? [Int] == numbers)
            #expect(last.kind is Int.Type)
            let named = try call.named.get()
            let recordedUnique: Set<AnyHashable> = [8]
            #expect(named.0 as? Int == 9)
            #expect(named.1 == recordedUnique)
        }
    }

    @Test("A tuple that holds a dictionary and a Result is recorded and answered as the caller's types")
    func tupleHoldingDictionaryAndResultIsRecordedAndAnswered() throws {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (fileSpy, double) in [(board.fileSpy, board as any Board), (spyBoard.fileSpy, spyBoard)] {
            let answered: [String: any Hashable] = ["Alan": 41]
            fileSpy.willReturn((kept: answered, last: .success(5)))
            let ages = ["Ada": 36]

            let filed = double.file((kept: ages, last: .success(1)))

            let expected = ["Alan": 41]
            #expect(filed.kept == expected)
            #expect(try filed.last.get() == 5)
            let entry = try #require(fileSpy.lastCall)
            #expect(entry.kept["Ada"] as? Int == 36)
            #expect(try entry.last.get() as? Int == 1)
        }
    }

    @Test("A tuple taken inout is written back as the caller's types")
    func inoutTupleIsWrittenBack() {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (swapSpy, double) in [(board.swapSpy, board as any Board), (spyBoard.swapSpy, spyBoard)] {
            swapSpy.willAnswerChanging { input in
                input.both = (2, "after")
                input.single = 3
            }
            // `var` because the call takes them `inout`.
            var (both, single) = ((1, "before"), 1)

            double.swap(&both, &single)

            #expect(both == (2, "after"))
            #expect(single == 3)
            #expect(swapSpy.lastCall?.both.0 as? Int == 1)
            #expect(swapSpy.lastCall?.both.1 as? String == "before")
        }
    }

    @Test("A type in parentheses is recorded and answered as the type")
    func typeInParenthesesIsRecordedAsTheType() {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (plainSpy, double) in [(board.plainSpy, board as any Board), (spyBoard.plainSpy, spyBoard)] {
            plainSpy.willReturn("Alan")

            #expect(double.plain("Ada") == "Alan")
            #expect(plainSpy.lastCall as? String == "Ada")
        }
    }

    @Test("A metatype in parentheses is recorded and answered as the metatype, alone and in a tuple")
    func metatypeInParenthesesIsRecorded() {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (markSpy, double) in [(board.markSpy, board as any Board), (spyBoard.markSpy, spyBoard)] {
            markSpy.willReturn((kind: Int.self, score: 2))

            let marked = double.mark(Int.self, (kind: Int.self, score: 1))

            #expect(marked?.kind == Int.self)
            #expect(marked?.score == 2)
            #expect(markSpy.lastCall?.kind is Int.Type)
            #expect(markSpy.lastCall?.entry.kind is Int.Type)
        }
    }

    @Test("A static function that returns an optional in parentheses answers nil until a test scripts it")
    func optionalInParenthesesStartsAtNil() async throws {
        try await BoardSpy.withFreshSpies {
            #expect(BoardSpy.find(1) == nil)
            #expect(BoardSpy.seek(1) == nil)
            BoardSpy.findSpy.willReturn(2)
            BoardSpy.seekSpy.willReturn(3)
            #expect(BoardSpy.find(1) == 2)
            #expect(BoardSpy.seek(1) == 3)
        }
        try await SpyBoard.withFreshSpies {
            #expect(SpyBoard.find(1) == nil)
            #expect(SpyBoard.seek(1) == nil)
            SpyBoard.findSpy.willReturn(2)
            SpyBoard.seekSpy.willReturn(3)
            #expect(SpyBoard.find(1) == 2)
            #expect(SpyBoard.seek(1) == 3)
        }
    }

    @Test("A type in parentheses labelled _ is recorded as the type, and a tuple keeps a part labelled _")
    func partsLabelledWithAnUnderscoreAreRecorded() {
        let board = makeBoardSpy()
        let spyBoard = makeSpyBoard()
        for (wrapSpy, double) in [(board.wrapSpy, board as any Board), (spyBoard.wrapSpy, spyBoard)] {
            wrapSpy.willReturn(("Alan", count: 2))

            let wrapped = double.wrap("Ada")

            #expect(wrapped == ("Alan", count: 2))
            #expect(wrapSpy.lastCall as? String == "Ada")
        }
    }

    @Test("An actor's tuple is recorded and answered")
    func actorTupleIsRecordedAndAnswered() async {
        let vault = SpyVault(open: ("gold", 2))

        let opened = await vault.open(("key", 1))

        #expect(opened == ("gold", 2))
        #expect(vault.openSpy.lastCall?.0 as? String == "key")
    }

    #if swift(>=6.2) && (os(macOS) || os(Linux))
        @Test("A scripted tuple with a part of another type stops the test, naming the spy and both types")
        func wrongTypeInTupleStopsTheTest() async throws {
            let result = await #expect(processExitsWith: .failure, observing: Self.standardError) {
                let board = makeBoardSpy()
                _ = board.rank((item: 1, score: 1))
            }

            let output = String(bytes: try #require(result).standardErrorContent, encoding: .utf8) ?? ""
            #expect(output.contains("@GenerateSpies: rankSpy answered String, not Int"))
        }

        @Test("An inout tuple with a part changed to another type stops the test, naming the argument and both types")
        func wrongTypeInInoutTupleStopsTheTest() async throws {
            let result = await #expect(processExitsWith: .failure, observing: Self.standardError) {
                let board = makeBoardSpy()
                board.swapSpy.willAnswerChanging { input in input.both = ("two", "after") }
                // `var` because the call takes them `inout`.
                var (both, single) = ((1, "before"), 1)
                board.swap(&both, &single)
            }

            let output = String(bytes: try #require(result).standardErrorContent, encoding: .utf8) ?? ""
            #expect(output.contains("@GenerateSpies: swapSpy changed 'both' to String, not Int"))
        }
    #endif
}

private func makeBoardSpy() -> BoardSpy {
    BoardSpy(rank: (item: "first", score: 1), file: (kept: [:], last: .success(0)), wrap: (0, count: 0), plain: 0)
}

private func makeSpyBoard() -> SpyBoard {
    SpyBoard(rank: (item: "first", score: 1), file: (kept: [:], last: .success(0)), wrap: (0, count: 0), plain: 0)
}

@GenerateSpies
private protocol Board {
    static func find<Value: Sendable>(_ key: Value) -> (Value?)
    static func seek<Value: Sendable>(_ key: Value) -> (_: Value?)
    func pair<Value>(_ both: (Value, Int))
    func rank<Item: Hashable>(_ entry: (item: Item, score: Int)) -> (item: Item, score: Int)
    func best<Item: Hashable, Key>(for key: Key) async throws -> (key: Key, item: Item)?
    func note<Value>(_ entry: @autoclosure () throws -> (Value, count: Int)) rethrows
    func sort<Item: Hashable>(
        _ rows: [(item: Item, score: Int)],
        last: ((Item?, [Item]), kind: Item.Type)?,
        named: Result<(Item, Set<Item>), any Error>
    ) -> [String: (Item, [Item])]
    func file<Item: Hashable>(
        _ entry: (kept: [String: Item], last: Result<Item, any Error>)
    ) -> (kept: [String: Item], last: Result<Item, any Error>)
    func swap<First, Second>(_ both: inout (First, Second), _ single: inout (First))
    func wrap<Value>(_ single: (_: Value)) -> (_: Value, count: Int)
    func plain<Value>(_ single: (Value)) -> (Value)
    func mark<Value>(
        _ kind: (Value.Type),
        _ entry: (kind: (Value.Type), score: Int)
    ) -> (kind: (Value.Type), score: Int)?
}

@GenerateSpies
private final class SpyBoard: Board {
    @Spied static func find<Value: Sendable>(_ key: Value) -> (Value?)
    @Spied static func seek<Value: Sendable>(_ key: Value) -> (_: Value?)
    @Spied func pair<Value>(_ both: (Value, Int))
    @Spied func rank<Item: Hashable>(_ entry: (item: Item, score: Int)) -> (item: Item, score: Int)
    @Spied func best<Item: Hashable, Key>(for key: Key) async throws -> (key: Key, item: Item)?
    @Spied func note<Value>(_ entry: @autoclosure () throws -> (Value, count: Int)) rethrows
    @Spied func sort<Item: Hashable>(
        _ rows: [(item: Item, score: Int)],
        last: ((Item?, [Item]), kind: Item.Type)?,
        named: Result<(Item, Set<Item>), any Error>
    ) -> [String: (Item, [Item])]
    @Spied func file<Item: Hashable>(
        _ entry: (kept: [String: Item], last: Result<Item, any Error>)
    ) -> (kept: [String: Item], last: Result<Item, any Error>)
    @Spied func swap<First, Second>(_ both: inout (First, Second), _ single: inout (First))
    @Spied func wrap<Value>(_ single: (_: Value)) -> (_: Value, count: Int)
    @Spied func plain<Value>(_ single: (Value)) -> (Value)
    @Spied func mark<Value>(
        _ kind: (Value.Type),
        _ entry: (kind: (Value.Type), score: Int)
    ) -> (kind: (Value.Type), score: Int)?
}

@GenerateSpies
private actor SpyVault {
    @Spied func open<Value: Sendable>(_ key: (Value, Int)) async -> (Value, Int)
}

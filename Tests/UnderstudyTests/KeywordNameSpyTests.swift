//
//  KeywordNameSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double behaves once the compiler builds it when a requirement's name is written
/// in backticks: its spy drops the backticks from its name, and a name in backticks overloads the
/// same name without them.
@Suite("Generated doubles of names in backticks")
struct KeywordNameSpyTests {
    @Test("A spy of a keyword name in backticks is named without them and records calls")
    func keywordNameSpyRecordsCalls() {
        let protocolLedger = LedgerSpy()
        let classLedger = SpyLedger()

        protocolLedger.repeat(2)
        classLedger.repeat(3)

        let expectedProtocolCounts = [2]
        let expectedClassCounts = [3]
        #expect(protocolLedger.repeatSpy.calls == expectedProtocolCounts)
        #expect(classLedger.repeatSpy.calls == expectedClassCounts)
    }

    @Test("A spy of a keyword name in backticks, self too, takes its answer under that name")
    func keywordNameSpyTakesItsAnswer() {
        let protocolLedger = LedgerSpy(return: 4, self: 5)
        let classLedger = SpyLedger(return: 7, self: 8)

        #expect(protocolLedger.return() == 4)
        #expect(classLedger.return() == 7)
        #expect(protocolLedger.`self`() == 5)
        #expect(classLedger.`self`() == 8)
        #expect(protocolLedger.returnSpy.callCount == 1)
        #expect(classLedger.returnSpy.callCount == 1)
        #expect(protocolLedger.selfSpy.callCount == 1)
        #expect(classLedger.selfSpy.callCount == 1)
    }

    @Test("A spy of self takes its answer apart from a requirement named like the name it uses inside")
    func selfAnswerStaysApartFromItsInsideName() {
        let protocolLedger = LedgerSpy(self: 5, understudySelfAnswer: 6)
        let classLedger = SpyLedger(self: 8, understudySelfAnswer: 9)

        #expect(protocolLedger.`self`() == 5)
        #expect(protocolLedger.understudySelfAnswer() == 6)
        #expect(classLedger.`self`() == 8)
        #expect(classLedger.understudySelfAnswer() == 9)
    }

    @Test("A spy reads a parameter named like a keyword in backticks, and records its value")
    func keywordParameterIsRecorded() {
        let protocolLedger = LedgerSpy()
        let classLedger = SpyLedger()

        protocolLedger.move(return: 2)
        classLedger.move(return: 3)
        protocolLedger.run(return: 4) { Issue.record("the protocol spy called the work") }
        classLedger.run(return: 5) { Issue.record("the class spy called the work") }

        let expectedProtocolMoves = [2]
        let expectedClassMoves = [3]
        let expectedProtocolRuns = [4]
        let expectedClassRuns = [5]
        #expect(protocolLedger.moveSpy.calls == expectedProtocolMoves)
        #expect(classLedger.moveSpy.calls == expectedClassMoves)
        #expect(protocolLedger.runSpy.calls == expectedProtocolRuns)
        #expect(classLedger.runSpy.calls == expectedClassRuns)
    }

    @Test("A protocol spy reads a subscript index named like a keyword in backticks")
    func keywordIndexIsRecorded() {
        let shelf = ShelfSpy()

        _ = shelf[6]

        let expectedIndices = [6]
        #expect(shelf.subscriptSpy.calls == expectedIndices)
    }

    // Swift 6.4 is the first to expand a body macro on a subscript's `get`.
    #if compiler(>=6.4)
        @Test("A class spy reads a subscript index named like a keyword in backticks")
        func classKeywordIndexIsRecorded() {
            let shelf = SpyShelf()

            _ = shelf[7]

            let expectedIndices = [7]
            #expect(shelf.subscriptSpy.calls == expectedIndices)
        }
    #endif

    @Test("A name in backticks and the same name without them are overloads, each with its own spy")
    func backtickedNameOverloadsTheSameName() {
        let protocolLedger = LedgerSpy()
        let classLedger = SpyLedger()

        protocolLedger.post(first: "rent")
        protocolLedger.post(second: "food")
        classLedger.post(first: "fuel")

        let expectedFirst = ["rent"]
        let expectedSecond = ["food"]
        let expectedClassFirst = ["fuel"]
        #expect(protocolLedger.postFirstSpy.calls == expectedFirst)
        #expect(protocolLedger.postSecondSpy.calls == expectedSecond)
        #expect(classLedger.postFirstSpy.calls == expectedClassFirst)
        #expect(classLedger.postSecondSpy.callCount == 0)
    }

    @Test("A protocol named in backticks, and its child, get spies named without them")
    func escapedProtocolSpyIsNamedWithoutBackticks() {
        let dock = DockSpy()
        let pier = PierSpy(dock: dock)

        pier.moor(boat: "ferry")
        pier.tie(rope: "bow line")

        let expectedBoats = ["ferry"]
        let expectedRopes = ["bow line"]
        #expect(dock.moorSpy.calls == expectedBoats)
        #expect(pier.tieSpy.calls == expectedRopes)
    }

    @Test("A child of a parent named with its module, even in backticks, takes its spy and forwards to it")
    func moduleQualifiedParentForwards() {
        let quay = QuaySpy(wharf: WharfSpy())
        let slipway = SlipwaySpy(dock: DockSpy())

        quay.load(crate: "tea")
        quay.unload(crate: "salt")
        slipway.moor(boat: "tug")

        let expectedLoads = ["tea"]
        let expectedUnloads = ["salt"]
        let expectedBoats = ["tug"]
        #expect(quay.wharfSpy.loadSpy.calls == expectedLoads)
        #expect(quay.unloadSpy.calls == expectedUnloads)
        #expect(slipway.dockSpy.moorSpy.calls == expectedBoats)
    }

    @Test("A child of a parent whose spy's label is a keyword takes it and forwards to it")
    func keywordLabelledParentForwards() {
        let seminar = SeminarSpy(class: ClassSpy())

        seminar.enrol(student: "Mona")

        let expectedStudents = ["Mona"]
        #expect(seminar.classSpy.enrolSpy.calls == expectedStudents)
    }
}

/// Keeps a ledger whose entries a test checks.
@GenerateSpies
private protocol Ledger {
    func `repeat`(_ count: Int)
    func `return`() -> Int
    func `self`() -> Int
    func understudySelfAnswer() -> Int
    func move(return: Int)
    func run(return: Int, _ body: () throws -> Void) rethrows
    func post(first entry: String)
    // A name in backticks that needs none is this test's subject.
    func `post`(second entry: String)
}

/// A ledger whose answers the test scripts.
///
/// Conformances:
/// - `Ledger`, so a test can pass it where a ledger is expected.
@GenerateSpies
private final class SpyLedger: Ledger {
    @Spied func `repeat`(_ count: Int)
    @Spied func `return`() -> Int
    @Spied func `self`() -> Int
    @Spied func understudySelfAnswer() -> Int
    @Spied func move(return: Int)
    @Spied func run(return: Int, _ body: () throws -> Void) rethrows
    @Spied func post(first entry: String)
    @Spied func `post`(second entry: String)
}

/// A shelf read by a position named like a keyword.
@GenerateSpies
private protocol Shelf {
    subscript(return: Int) -> Int { get }
}

#if compiler(>=6.4)
    /// A shelf whose answers the test scripts.
    ///
    /// Conformances:
    /// - `Shelf`, so a test can pass it where a shelf is expected.
    @GenerateSpies
    private final class SpyShelf: Shelf {
        subscript(return: Int) -> Int {
            @Spied get { }
        }
    }
#endif

/// A dock whose name is written in backticks, though it needs none: this test's subject.
@GenerateSpies
private protocol `Dock` {
    func moor(boat: String)
}

/// A pier that is a dock written in backticks, so its spy forwards to the escaped parent's spy.
@GenerateSpies
private protocol `Pier`: `Dock` {
    func tie(rope: String)
}

/// A wharf that crates are loaded on.
@GenerateSpies
private protocol Wharf {
    func load(crate: String)
}

/// A quay that is a wharf named with this module, so its spy forwards to `WharfSpy` all the same.
@GenerateSpies
private protocol Quay: UnderstudyTests.Wharf {
    func unload(crate: String)
}

/// A slipway that is the dock in backticks named with this module.
@GenerateSpies
private protocol Slipway: UnderstudyTests.`Dock` { }

/// A class of students, whose spy's label in a child's spy is the keyword `class`.
@GenerateSpies
private protocol Class {
    func enrol(student: String)
}

/// A seminar that is a class, so its spy takes `class:`.
@GenerateSpies
private protocol Seminar: Class { }

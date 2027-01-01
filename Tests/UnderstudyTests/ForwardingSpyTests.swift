//
//  ForwardingSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// A double written by hand in front of a working fake: its spies keep every call, and it passes on
/// each one the test scripts no answer for.
@Suite("Spies in front of a working fake")
struct ForwardingSpyTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let shelf: WorkingShelf
    private let double: SpyShelf

    init() {
        shelf = WorkingShelf()
        double = SpyShelf(shelf: shelf)
    }

    @Test("A call with no script reaches the fake, answers what it answers, and is recorded")
    func unscriptedCallsReachTheFake() async throws {
        try double.add("Dune")
        try await double.lend("Dune", to: "Ana")

        let borrower = await double.borrower(of: "Dune")

        let expected = ["Dune"]
        #expect(double.titles() == expected)
        #expect(borrower == "Ana")
        #expect(double.addSpy.calls == expected)
        #expect(double.titlesSpy.callCount == 1)
        #expect(double.lendSpy.lastCall?.reader == "Ana")
        #expect(double.borrowerSpy.calls == expected)
    }

    @Test("An error the fake throws reaches the caller")
    func errorOfTheFakeReachesTheCaller() async {
        #expect(throws: ShelfError.noTitle) {
            try double.add("")
        }
        await #expect(throws: ShelfError.notHere) {
            try await double.lend("Emma", to: "Ana")
        }
    }

    @Test("A scripted answer never reaches the fake, and the calls after a one-off one do")
    func scriptedAnswersComeFirst() async throws {
        double.addSpy.willGiveNext(.failure(ShelfError.full))
        #expect(throws: ShelfError.full) {
            try double.add("Dune")
        }
        try double.add("Emma")

        let onlyEmma = ["Emma"]
        #expect(shelf.titles() == onlyEmma)

        let nothing: [String] = []
        double.titlesSpy.willReturnNext(nothing)
        #expect(double.titles().isEmpty)
        #expect(double.titles() == onlyEmma)

        double.lendSpy.willThrow(ShelfError.closed)
        await #expect(throws: ShelfError.closed) {
            try await double.lend("Emma", to: "Ana")
        }
        #expect(await shelf.borrower(of: "Emma") == nil)
    }

    @Test("An answer by argument answers its argument, and other arguments reach the fake")
    func answerByArgumentAnswersOnlyItsArgument() async throws {
        try double.add("Dune")
        try await double.lend("Dune", to: "Ana")
        double.borrowerSpy.willReturn("Omar", for: "Emma")

        #expect(await double.borrower(of: "Emma") == "Omar")
        #expect(await double.borrower(of: "Dune") == "Ana")
    }

    @Test("Reset forgets the calls and keeps passing them on")
    func resetKeepsForwarding() throws {
        try double.add("Dune")

        double.addSpy.reset()
        double.nameSpy.reset()
        try double.add("Emma")
        double.name = "Fiction"

        let titles = ["Dune", "Emma"]
        let lastTitle = ["Emma"]
        #expect(shelf.titles() == titles)
        #expect(double.addSpy.calls == lastTitle)
        #expect(shelf.name == "Fiction")
    }

    @Test("willForward passes calls on again after an answer was scripted")
    func willForwardGoesBackToTheFake() throws {
        let nothing: [String] = []
        double.addSpy.willThrow(ShelfError.full)
        double.titlesSpy.willReturn(nothing)
        double.titlesSpy.willReturn(nothing, when: { _ in true })

        double.addSpy.willForward()
        double.titlesSpy.willForward()
        try double.add("Dune")

        let expected = ["Dune"]
        #expect(double.titles() == expected)
    }

    @Test("A held call reaches the fake once the test resumes it with its scripted answer")
    func heldCallWaitsBeforeForwarding() async throws {
        let desk = WorkingDesk()
        let deskDouble = SpyDesk(desk: desk)
        let held = deskDouble.lendSpy.holdNextCall()

        async let lending: Void = deskDouble.lend("Dune")
        // Checked with no throw: a test that ended here would leave the call held.
        #expect(await held.arrived(within: callWindow) == "Dune")
        let lentWhileHeld = await desk.lent
        held.resumeWithScriptedAnswer()
        try await lending

        let expected = ["Dune"]
        #expect(lentWhileHeld.isEmpty)
        #expect(await desk.lent == expected)
    }

    @Test("A held call resumed with another answer never reaches the fake")
    func heldCallResumedWithAnAnswerStaysOffTheFake() async throws {
        let desk = WorkingDesk()
        let deskDouble = SpyDesk(desk: desk)
        let held = deskDouble.lendSpy.holdNextCall()
        held.resume(throwing: ShelfError.closed)

        await #expect(throws: ShelfError.closed) {
            try await deskDouble.lend("Dune")
        }
        #expect(await desk.lent.isEmpty)
    }

    @Test("An inout argument is changed by the fake, or by the answer the test scripts")
    func inoutArgumentsAreForwarded() async throws {
        // `var` because the shelf takes it `inout`.
        var title = "dune"
        // `var` because the shelf takes it `inout`.
        var code = 1
        double.capitalize(&title)
        try await double.renumber(&code)
        #expect(title == "DUNE")
        #expect(code == 101)

        double.capitalizeSpy.willAnswerChanging { text in
            text += "!"
        }
        double.renumberSpy.willAnswerChanging { number in
            number = 0
        }
        double.capitalize(&title)
        try await double.renumber(&code)

        let titles = ["dune", "DUNE"]
        let codes = [1, 101]
        #expect(title == "DUNE!")
        #expect(code == 0)
        #expect(double.capitalizeSpy.calls == titles)
        #expect(double.renumberSpy.calls == codes)
    }

    @Test("A property's gets and sets reach the fake and are recorded, until the test scripts it")
    func propertyIsForwarded() {
        double.name = "Fiction"
        #expect(shelf.name == "Fiction")
        #expect(double.name == "Fiction")

        double.nameSpy.willReturn("Scripted")
        #expect(double.name == "Scripted")
        double.name = "Kept by the spy"
        #expect(double.name == "Kept by the spy")
        #expect(double.nameSpy.value == "Kept by the spy")
        #expect(shelf.name == "Fiction")

        double.nameSpy.willForward()
        #expect(double.name == "Fiction")

        let names = ["Fiction", "Kept by the spy"]
        #expect(double.nameSpy.sets == names)
        #expect(double.nameSpy.getCount == 4)
    }

    @Test("An inout argument of an async or a throwing call stays as it was when the spy forwards")
    func forwardedInoutArgumentsStay() async throws {
        let asyncSpy = Spy<Int, String>.forwarding()
        let throwingSpy = ThrowingSpy<Int, String>.forwarding()
        // `var` because the spies take it `inout`.
        var code = 1

        #expect(await asyncSpy.scriptedResponse(toChanging: &code) == nil)
        #expect(try throwingSpy.scriptedAnswer(toChanging: &code) == nil)
        #expect(code == 1)

        asyncSpy.willAnswerChanging { number in
            number += 1
            return "changed"
        }
        throwingSpy.willThrow(ShelfError.closed)
        #expect(await asyncSpy.scriptedResponse(toChanging: &code) == "changed")
        #expect(throws: ShelfError.closed) {
            try throwingSpy.scriptedAnswer(toChanging: &code)
        }
        #expect(code == 2)
        #expect(asyncSpy.callCount == 2)
        #expect(throwingSpy.callCount == 2)
    }

    @Test("A forwarded call that isn't async leaves the hold for the next async call")
    func callThatIsNotAsyncLeavesTheHold() async {
        let spy = Spy<Int, String>.forwarding()
        let held = spy.holdNextCall()
        // Resumed before the calls, so the one that takes the hold returns this at once.
        held.resume(returning: "held")
        // `var` because the spy takes it `inout`.
        var code = 1

        #expect(spy.scriptedAnswer(to: code) == nil)
        #expect(spy.scriptedAnswer(toChanging: &code) == nil)
        #expect(await spy.scriptedResponse(to: code) == "held")
    }

    @Test("A call order sees the calls a double passes on")
    func callOrderSeesForwardedCalls() throws {
        let order = CallOrder()
        order.watch(double.addSpy, as: "add")
        order.watch(double.titlesSpy, as: "titles")

        try double.add("Dune")
        _ = double.titles()

        let expected = ["add", "titles"]
        #expect(order.names == expected)
    }

    @Test("Strict spies check forwarded calls like any others")
    func forwardedCallsMeetExpectations() throws {
        double.addSpy.expect("Dune")

        try double.add("Dune")

        #expect(double.addSpy.verify().isEmpty)
    }
}

// Why the shelf refuses a book.
//
// Conformances:
// - `Error`, so the shelf can throw it.
// - `Equatable`, so a test can check which error came out.
private enum ShelfError: Error, Equatable {
    case noTitle
    case notHere
    case full
    case closed
}

// What the code under test would use.
private protocol Shelf: AnyObject {
    var name: String { get set }

    func add(_ title: String) throws
    func titles() -> [String]
    func lend(_ title: String, to reader: String) async throws
    func borrower(of title: String) async -> String?
    func capitalize(_ title: inout String)
    func renumber(_ code: inout Int) async throws
}

// A shelf that works, in memory.
private final class WorkingShelf: Shelf {
    // `var` because `add` fills it.
    private var books: [String]
    // `var` because `lend` fills it.
    private var readers: [String: String]
    // `var` because the code under test renames the shelf.
    var name: String

    init() {
        books = []
        readers = [:]
        name = "New"
    }

    func add(_ title: String) throws {
        guard !title.isEmpty else {
            throw ShelfError.noTitle
        }
        books.append(title)
    }

    func titles() -> [String] {
        books
    }

    func lend(_ title: String, to reader: String) async throws {
        guard books.contains(title) else {
            throw ShelfError.notHere
        }
        readers[title] = reader
    }

    func borrower(of title: String) async -> String? {
        readers[title]
    }

    func capitalize(_ title: inout String) {
        title = title.uppercased()
    }

    func renumber(_ code: inout Int) async throws {
        code += 100
    }
}

// The double, written by hand: each requirement asks its spy first.
private final class SpyShelf: Shelf {
    let nameSpy: PropertySpy<String>
    let addSpy: ThrowingSpy<String, Void>
    let titlesSpy: Spy<Void, [String]>
    let lendSpy: ThrowingSpy<(title: String, reader: String), Void>
    let borrowerSpy: Spy<String, String?>
    let capitalizeSpy: Spy<String, Void>
    let renumberSpy: ThrowingSpy<Int, Void>
    private let shelf: WorkingShelf

    var name: String {
        get { nameSpy.scriptedValue() ?? shelf.name }
        set {
            if nameSpy.shouldForwardSet(of: newValue) {
                shelf.name = newValue
            }
        }
    }

    init(shelf: WorkingShelf) {
        self.shelf = shelf
        nameSpy = .forwarding()
        addSpy = .forwarding()
        titlesSpy = .forwarding()
        lendSpy = .forwarding()
        borrowerSpy = .forwarding()
        capitalizeSpy = .forwarding()
        renumberSpy = .forwarding()
    }

    func add(_ title: String) throws {
        try addSpy.scriptedAnswer(to: title) ?? shelf.add(title)
    }

    func titles() -> [String] {
        titlesSpy.scriptedAnswer(to: ()) ?? shelf.titles()
    }

    func lend(_ title: String, to reader: String) async throws {
        guard try await lendSpy.scriptedResponse(to: (title: title, reader: reader)) == nil else {
            return
        }
        try await shelf.lend(title, to: reader)
    }

    func borrower(of title: String) async -> String? {
        guard let borrower = await borrowerSpy.scriptedResponse(to: title) else {
            return await shelf.borrower(of: title)
        }
        return borrower
    }

    func capitalize(_ title: inout String) {
        guard capitalizeSpy.scriptedAnswer(toChanging: &title) == nil else {
            return
        }
        shelf.capitalize(&title)
    }

    func renumber(_ code: inout Int) async throws {
        guard try await renumberSpy.scriptedResponse(toChanging: &code) == nil else {
            return
        }
        try await shelf.renumber(&code)
    }
}

// What lends books, from any task.
private protocol Desk: Sendable {
    func lend(_ title: String) async throws
}

// A desk that works, on an actor.
private actor WorkingDesk: Desk {
    // `var` because `lend` adds to it.
    private(set) var lent: [String]

    init() {
        lent = []
    }

    func lend(_ title: String) {
        lent.append(title)
    }
}

// The desk's double, written by hand.
private final class SpyDesk: Desk {
    let lendSpy: ThrowingSpy<String, Void>
    private let desk: WorkingDesk

    init(desk: WorkingDesk) {
        self.desk = desk
        lendSpy = .forwarding()
    }

    func lend(_ title: String) async throws {
        guard try await lendSpy.scriptedResponse(to: title) == nil else {
            return
        }
        await desk.lend(title)
    }
}

//
//  ProtocolSpyForwardingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The spy `@GenerateSpies` writes next to a protocol, created with `init(forwardingTo:)`: a call
/// with no script goes to the working fake, and every call is recorded.
@Suite("Protocol spies in front of a working fake")
struct ProtocolSpyForwardingTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let shelf: PaperShelf
    private let double: ShelvingSpy

    init() {
        shelf = PaperShelf()
        double = ShelvingSpy(forwardingTo: shelf)
    }

    @Test("A call with no script reaches the fake, answers what it answers, and is recorded")
    func unscriptedCallForwardsAndRecords() async throws {
        try double.add("Dune", at: 0)
        try await double.lend("Dune")

        let expected = ["Dune"]
        #expect(double.titles() == expected)
        #expect(await double.borrowed() == expected)
        #expect(double.addSpy.lastCall?.title == "Dune")
        #expect(double.lendSpy.calls == expected)
        #expect(double.titlesSpy.callCount == 1)
        #expect(double.borrowedSpy.callCount == 1)
    }

    @Test("An error the fake throws reaches the caller, as the type a typed throws names")
    func errorOfTheFakeReachesTheCaller() async {
        #expect(throws: ShelvingError.noTitle) {
            try double.add("", at: 0)
        }
        await #expect(throws: ShelvingError.notHere) {
            try await double.lend("Emma")
        }
    }

    @Test("A scripted answer or error wins over the fake, which never sees the call")
    func scriptedAnswerWinsOverTheFake() async throws {
        double.addSpy.willGiveNext(.failure(ShelvingError.full))
        #expect(throws: ShelvingError.full) {
            try double.add("Dune", at: 0)
        }
        try double.add("Emma", at: 0)
        double.lendSpy.willReturn(())
        try await double.lend("Not on the shelf")

        let onlyEmma = ["Emma"]
        #expect(shelf.titles() == onlyEmma)
        #expect(double.addSpy.callCount == 2)

        let scripted = ["Ulysses"]
        double.titlesSpy.willReturn(scripted)
        #expect(double.titles() == scripted)
        double.titlesSpy.willForward()
        #expect(double.titles() == onlyEmma)
    }

    @Test("An answer by argument answers its argument, and any other argument reaches the fake")
    func answerByArgumentWinsOnlyForItsArgument() throws {
        try double.add("Dune", at: 0)
        double.positionSpy.willReturn(9, for: "Emma")

        #expect(double.position(of: "Emma") == 9)
        #expect(double.position(of: "Dune") == 0)
        #expect(double.position(of: "Ulysses") == nil)
    }

    @Test("After reset(), calls reach the fake again, and the calls before are forgotten")
    func resetKeepsForwarding() throws {
        try double.add("Dune", at: 0)
        double.addSpy.reset()

        try double.add("Emma", at: 1)

        let expected = ["Dune", "Emma"]
        #expect(shelf.titles() == expected)
        #expect(double.addSpy.callCount == 1)
    }

    @Test("A property's get and set reach the fake and are recorded, until the test scripts a value")
    func propertyGetAndSetForward() {
        double.label = "Fiction"

        let expectedSets = ["Fiction"]
        #expect(shelf.label == "Fiction")
        #expect(double.label == "Fiction")
        #expect(double.labelSpy.sets == expectedSets)
        #expect(double.labelSpy.getCount == 1)

        double.labelSpy.willReturn("Scripted")
        double.label = "Not for the fake"
        #expect(double.label == "Not for the fake")
        #expect(shelf.label == "Fiction")
    }

    @Test("A property with no set answers what the fake holds, or what a test sets on the double")
    func getOnlyPropertyForwards() throws {
        try double.add("Dune", at: 0)
        #expect(double.count == 1)

        double.count = 7

        #expect(double.count == 7)
        #expect(shelf.count == 1)
    }

    @Test("A subscript's get and set reach the fake and are recorded, and a scripted set doesn't")
    func subscriptGetAndSetForward() throws {
        try double.add("Dune", at: 0)
        double[0] = "Emma"
        #expect(shelf[0] == "Emma")
        #expect(double[0] == "Emma")
        #expect(double.subscriptPositionSetSpy.lastCall?.newValue == "Emma")

        double.subscriptPositionSetSpy.willReturn(())
        double[0] = "Not for the fake"
        double.subscriptPositionSpy.willReturn("Scripted")
        #expect(double[0] == "Scripted")
        #expect(shelf[0] == "Emma")
    }

    @Test("A subscript whose get throws, with a labelled index, reaches the fake with the label")
    func throwingSubscriptForwards() async throws {
        try double.add("Dune", at: 0)

        #expect(try await double[named: "Dune"] == 0)
        await #expect(throws: ShelvingError.notHere) {
            try await double[named: "Emma"]
        }
        double.subscriptNameSpy.willThrow(ShelvingError.full)
        await #expect(throws: ShelvingError.full) {
            try await double[named: "Dune"]
        }
    }

    @Test("A generic function reaches the fake with the caller's own types")
    func genericFunctionForwards() {
        #expect(double.echo(3) == 3)
        #expect(double.wrap("Dune") == .success("Dune"))
        #expect(double.find("Dune", as: Int.self) == nil)
        double.echoSpy.willReturn("scripted")
        #expect(double.echo("Dune") == "scripted")
        double.findSpy.willReturn(5)
        #expect(double.find("Dune", as: Int.self) == 5)
        double.findSpy.willReturn(nil)
        #expect(double.find("Dune", as: Int.self) == nil)
        #expect(double.echoSpy.callCount == 2)
    }

    @Test("An inout argument is changed by the fake, and by the script when there is one")
    func inoutArgumentForwards() async throws {
        // `var` because the calls below change it.
        var title = "dune"
        // `var` because the calls below change it.
        var copies = 1
        double.tidy(&title)
        try await double.count("Dune", into: &copies)
        #expect(title == "DUNE")
        #expect(copies == 5)

        double.tidySpy.willAnswerChanging { changed in
            changed = "scripted"
        }
        double.countIntoSpy.willAnswerChanging { changed in
            changed.copies = 0
        }
        double.tidy(&title)
        try await double.count("Dune", into: &copies)
        #expect(title == "scripted")
        #expect(copies == 0)
        let expected = ["dune", "DUNE"]
        #expect(double.tidySpy.calls == expected)
    }

    @Test("A generic inout argument is changed by the fake")
    func genericInoutArgumentForwards() {
        // `var` because the call below changes it.
        var numbers = [1, 2]
        double.reverse(&numbers)

        let expected = [2, 1]
        #expect(numbers == expected)
        #expect(double.reverseSpy.callCount == 1)
    }

    @Test("A rethrows function gives the fake the caller's closure, whose error reaches the caller")
    func rethrowsFunctionForwards() throws {
        try double.add("Dune", at: 0)
        // `var` because the closure adds to it.
        var seen: [String] = []
        double.each { title in
            seen.append(title)
        }

        let expected = ["Dune"]
        #expect(seen == expected)
        #expect(throws: ShelvingError.full) {
            try double.each { _ in
                throw ShelvingError.full
            }
        }
        double.eachSpy.willReturn(())
        double.each { title in
            seen.append(title)
        }
        #expect(seen == expected)
        #expect(double.eachSpy.callCount == 3)
    }

    @Test("An autoclosure is evaluated once, recorded and passed on")
    func autoclosureForwards() throws {
        // `var` because each evaluation adds one.
        var evaluations = 0
        let message = {
            evaluations += 1
            return "moved"
        }

        double.log(message())
        try double.check(evaluations == 1)

        let expected = ["moved"]
        #expect(evaluations == 1)
        #expect(shelf.messages == expected)
        #expect(double.logSpy.calls == expected)
        #expect(throws: ShelvingError.full) {
            try double.check(false)
        }
    }

    @Test("An escaping closure is recorded and reaches the fake")
    func escapingClosureForwards() {
        // `var` because the closure sets it.
        var isDone = false
        double.close {
            isDone = true
        }

        #expect(isDone)
        #expect(double.closeSpy.callCount == 1)
    }

    @Test("A requirement the fake can't get keeps its first answer, which the initializer takes")
    func requirementsLeftOut() {
        double.sum(1, 2)
        #expect(shelf.messages.isEmpty)
        #expect(double.sumSpy.callCount == 1)

        let counting = CountingSpy(forwardingTo: WorkingCounter(), total: CountResult(count: 7))
        #expect(counting.total(1, 2) == CountResult(count: 7))
        #expect(counting.next() == 1)
    }

    @Test("A held call reaches the fake only once the test resumes it")
    func heldCallWaitsBeforeForwarding() async throws {
        let ledger = WorkingRegister()
        let register = RegisterSpy(forwardingTo: ledger)
        let held = register.recordSpy.holdNextCall()

        async let recording: Void = register.record("Dune")
        // Checked with no throw: a test that ended here would leave the call held.
        #expect(await held.arrived(within: callWindow) == "Dune")
        #expect(await ledger.lines.isEmpty)
        held.resumeWithScriptedAnswer()
        try await recording

        let expected = ["Dune"]
        #expect(await ledger.lines == expected)
    }
}

// What a shelf of books does: one requirement for each shape a spy passes on, and `sum`, which it
// can't.
@GenerateSpies
private protocol Shelving {
    var label: String { get set }
    var count: Int { get }

    subscript(position: Int) -> String { get set }

    subscript(named name: String) -> Int { get async throws(ShelvingError) }

    func add(_ title: String, at position: Int) throws
    func titles() -> [String]
    func position(of title: String) -> Int?
    func lend(_ title: String) async throws(ShelvingError)
    func borrowed() async -> [String]
    func echo<Value: Equatable>(_ value: Value) -> Value
    func wrap<Value>(_ value: Value) -> Result<Value, ShelvingError>
    func find<Value>(_ title: String, as type: Value.Type) -> Value?
    func tidy(_ title: inout String)
    func count(_ title: String, into copies: inout Int) async throws
    func reverse<Value>(_ values: inout [Value])
    func each(_ body: (String) throws -> Void) rethrows
    func log(_ message: @autoclosure () -> String)
    func check(_ condition: @autoclosure () throws -> Bool) throws
    func close(_ completion: @escaping () -> Void)
    func sum(_ numbers: Int...)
}

private enum ShelvingError: Error {
    case full
    case notHere
    case noTitle
}

// A shelf that works, in memory.
private final class PaperShelf: Shelving {
    // `var` because the protocol lets anyone set it.
    var label: String
    // `var` because `add` adds to it.
    private var books: [String]
    // `var` because `lend` adds to it.
    private var lent: [String]
    // `var` because `log` adds to it.
    private(set) var messages: [String]

    var count: Int {
        books.count
    }

    init() {
        label = ""
        books = []
        lent = []
        messages = []
    }

    subscript(position: Int) -> String {
        get { books[position] }
        set { books[position] = newValue }
    }

    subscript(named name: String) -> Int {
        get async throws(ShelvingError) {
            guard let position = position(of: name) else {
                throw .notHere
            }
            return position
        }
    }

    func add(_ title: String, at position: Int) throws {
        guard !title.isEmpty else {
            throw ShelvingError.noTitle
        }
        books.insert(title, at: position)
    }

    func titles() -> [String] {
        books
    }

    func position(of title: String) -> Int? {
        books.firstIndex(of: title)
    }

    func lend(_ title: String) async throws(ShelvingError) {
        guard books.contains(title) else {
            throw .notHere
        }
        lent.append(title)
    }

    func borrowed() async -> [String] {
        lent
    }

    func echo<Value: Equatable>(_ value: Value) -> Value {
        value
    }

    func wrap<Value>(_ value: Value) -> Result<Value, ShelvingError> {
        .success(value)
    }

    func find<Value>(_ title: String, as _: Value.Type) -> Value? {
        books.first { book in book == title } as? Value
    }

    func tidy(_ title: inout String) {
        title = title.uppercased()
    }

    func count(_ title: String, into copies: inout Int) async throws {
        copies += title.count
    }

    func reverse<Value>(_ values: inout [Value]) {
        values.reverse()
    }

    func each(_ body: (String) throws -> Void) rethrows {
        try books.forEach(body)
    }

    func log(_ message: @autoclosure () -> String) {
        messages.append(message())
    }

    func check(_ condition: @autoclosure () throws -> Bool) throws {
        guard try condition() else {
            throw ShelvingError.full
        }
    }

    func close(_ completion: @escaping () -> Void) {
        completion()
    }

    func sum(_ numbers: Int...) {
        messages.append("\(numbers)")
    }
}

private struct CountResult: Equatable {
    let count: Int
}

// A counter whose `total` a spy can't pass on, and has no obvious answer for.
@GenerateSpies
private protocol Counting {
    func next() -> Int
    func total(_ numbers: Int...) -> CountResult
}

// A counter that works. A struct, since the protocol sets nothing.
private struct WorkingCounter: Counting {
    func next() -> Int {
        1
    }

    func total(_ numbers: Int...) -> CountResult {
        CountResult(count: numbers.count)
    }
}

// What keeps lines, from any task.
@GenerateSpies
private protocol Register: Sendable {
    func record(_ line: String) async throws
}

// A register that works, on an actor.
private actor WorkingRegister: Register {
    // `var` because `record` adds to it.
    private(set) var lines: [String]

    init() {
        lines = []
    }

    func record(_ line: String) {
        lines.append(line)
    }
}

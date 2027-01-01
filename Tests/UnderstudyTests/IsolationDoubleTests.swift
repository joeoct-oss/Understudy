//
//  IsolationDoubleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How generated doubles of actors, main actor types and every access level behave once the
/// compiler builds them.
@Suite("Generated doubles of actors and isolated types")
struct IsolationDoubleTests {
    @Test("An actor double records calls and properties, read without await")
    func actorDoubleRecordsCallsAndPropertiesReadWithoutAwait() async throws {
        let store = SpyStore(count: 1, name: "main")

        try await store.save("apple")
        await store.setCount(2)
        let name = store.name()

        let expectedItems = ["apple"]
        let expectedCounts = [2]
        #expect(store.saveSpy.calls == expectedItems)
        #expect(store.countSpy.sets == expectedCounts)
        #expect(name == "main")
    }

    @Test("An actor protocol gets an actor spy that records and answers")
    func actorProtocolGetsAnActorSpy() async {
        let ledger = LedgerSpy(total: 5)

        await ledger.add(3)
        let total = await ledger.total

        let expectedAmounts = [3]
        #expect(ledger.addSpy.calls == expectedAmounts)
        #expect(total == 5)
    }

    @Test("An actor protocol's nonisolated properties are read and set on its spy without await")
    func actorSpysNonisolatedPropertyIsReadWithoutAwait() {
        let printer = PrinterSpy(name: "Office", note: "")
        printer.traySpy.willReturn("A4")

        let name = printer.name
        printer.note = "Out of paper"

        let expectedNotes = ["Out of paper"]
        #expect(name == "Office")
        #expect(printer.tray == "A4")
        #expect(printer.nameSpy.getCount == 1)
        #expect(printer.noteSpy.sets == expectedNotes)
    }

    @Test("A public actor protocol's nonisolated property can hold an optional, a closure or an associated type")
    func actorSpysNonisolatedPropertyHoldsAnyType() {
        let scanner = PageScannerSpy<Int>(latest: 7, label: { page in "Page \(page)" })
        scanner.owner = "Ana"

        #expect(scanner.latest == 7)
        #expect(scanner.label(2) == "Page 2")
        #expect(scanner.owner == "Ana")
        #expect(scanner.latestSpy.getCount == 1)
        #expect(scanner.labelSpy.getCount == 1)
        #expect(scanner.ownerSpy.getCount == 1)
    }

    @Test("An actor protocol's nonisolated async and static properties answer and count their reads")
    func actorSpysNonisolatedAsyncAndStaticPropertiesAnswer() async throws {
        try await PrinterSpy.withFreshSpies {
            let printer = PrinterSpy(name: "Office", note: "")
            printer.pagesLeftSpy.willReturn(12)
            PrinterSpy.makerSpy.willReturn("Inkwell")

            let pagesLeft = await printer.pagesLeft
            let maker = PrinterSpy.maker

            #expect(pagesLeft == 12)
            #expect(maker == "Inkwell")
            #expect(printer.pagesLeftSpy.getCount == 1)
            #expect(PrinterSpy.makerSpy.getCount == 1)
        }
    }

    @Test("A main actor double records values that aren't Sendable")
    @MainActor
    func mainActorDoubleRecordsValuesThatAreNotSendable() async {
        let gate = SpyGate(isOpen: true)
        let screen = Screen(title: "Cart")
        let ran = Spy<Void, Void>()

        gate.requireAccount(for: screen) {
            ran()
        }
        gate.requireAccountSpy.lastCall?.action()
        await gate.present(screen)

        #expect(gate.presentSpy.lastCall === screen)
        #expect(gate.isOpen())
        #expect(gate.requireAccountSpy.lastCall?.screen === screen)
        #expect(ran.callCount == 1)
    }

    @Test("Public, open, private, main-actor and Sendable-closure doubles build and record calls")
    @MainActor
    func doublesOfEveryAccessLevelAndIsolationBuildAndRecord() async {
        let gate = SpyOpenGate(isOpen: true)
        let adder = SpyAdder(sum: 6)
        let scheduler = SpyScheduler()
        let clock = PublicClockSpy(now: 1)
        let log = FileLogSpy()

        let open = gate.isOpen()
        let total = adder.sum(1, 2, 3)
        scheduler.schedule { @Sendable in }
        let now = clock.now()
        log.write("saved")

        let expectedNumbers = [[1, 2, 3]]
        let expectedLines = ["saved"]
        #expect(open)
        #expect(total == 6)
        #expect(adder.sumSpy.calls == expectedNumbers)
        #expect(scheduler.scheduleSpy.callCount == 1)
        #expect(now == 1)
        #expect(log.writeSpy.calls == expectedLines)
    }
}

/// Asks for an account before an action, on the main actor.
///
/// Requirements:
/// - `AnyObject`, because a gate is one shared object the screens hold.
@MainActor
private protocol AccountGate: AnyObject {
    func requireAccount(for screen: Screen, then action: @escaping () -> Void)
    func isOpen() -> Bool
    func present(_ screen: Screen) async
}

/// A screen, a class that isn't `Sendable`.
private final class Screen {
    let title: String

    init(title: String) {
        self.title = title
    }
}

/// An account gate that keeps each request and runs nothing, so the test decides.
///
/// Conformances:
/// - `AccountGate`, so a test can pass it where a gate is expected.
@GenerateSpies
@MainActor
private final class SpyGate: AccountGate {
    @Spied func requireAccount(for screen: Screen, then action: @escaping () -> Void)
    @Spied func isOpen() -> Bool
    @Spied func present(_ screen: Screen) async
}

/// Saves items, one at a time, on its own actor.
///
/// Requirements:
/// - `Actor`, so saves run one at a time and the double must be an actor too.
private protocol Store: Actor {
    var count: Int { get set }

    func save(_ item: String) async throws
    nonisolated func name() -> String
}

/// A store whose saves the test checks, an actor like the real one.
///
/// Conformances:
/// - `Store`, so a test can pass it where a store is expected.
@GenerateSpies
private actor SpyStore: Store {
    @SpiedProperty var count: Int

    @Spied func save(_ item: String) async throws
    @Spied nonisolated func name() -> String

    // Sets the count from outside the actor, as a test needs to.
    func setCount(_ value: Int) {
        count = value
    }
}

/// Adds amounts to a running total, on its own actor.
///
/// Requirements:
/// - `Actor`, so the total changes one amount at a time and its spy is an actor.
@GenerateSpies
private protocol Ledger: Actor {
    var total: Int { get }

    func add(_ amount: Int)
}

/// Prints one page at a time, on its own actor, and says which printer it is without waiting.
///
/// Conformances:
/// - `Actor`, so pages print one at a time and its spy is an actor.
@GenerateSpies
private protocol Printer: Actor {
    nonisolated static var maker: String { get }

    nonisolated var name: String { get }
    nonisolated var note: String { get set }
    nonisolated var pagesLeft: Int { get async }
    nonisolated var tray: String { get throws }

    func printPage(_ text: String)
}

/// Scans one page at a time, on its own actor, and says what it last scanned without waiting.
///
/// Conformances:
/// - `Actor`, so pages scan one at a time and its spy is an actor.
@GenerateSpies
public protocol PageScanner: Actor {
    /// What a scan of a page gives.
    associatedtype Scan: Sendable

    /// The last page's scan.
    nonisolated var latest: Scan { get }
    /// Names a page by its number.
    nonisolated var label: @Sendable (Int) -> String { get }
    /// Who the scanner belongs to, if anyone.
    nonisolated var owner: String? { get set }
}

/// A gate any thread may ask whether it is open, owned by the main actor.
@MainActor
public protocol OpenGate {
    /// Whether the gate is open.
    nonisolated func isOpen() -> Bool
}

/// An open, main-actor gate whose answer the test chose.
///
/// Conformances:
/// - `OpenGate`, so a test can pass it where a gate is expected.
@GenerateSpies
@MainActor
open class SpyOpenGate: OpenGate {
    /// The answer the test chose.
    @Spied nonisolated public func isOpen() -> Bool
}

/// Adds any count of numbers.
public protocol Adder {
    /// The total of `numbers`.
    func sum(_ numbers: Int...) -> Int
}

/// A public adder that keeps every list of numbers it was given.
///
/// Conformances:
/// - `Adder`, so a test can pass it where an adder is expected.
@GenerateSpies
public final class SpyAdder: Adder {
    /// The total the test chose; the spy keeps each list of numbers.
    @Spied public func sum(_ numbers: Int...) -> Int
}

/// Runs work later, on any thread.
private protocol Scheduler {
    func schedule(_ work: @escaping @Sendable () -> Void)
}

/// A scheduler that keeps the work and never runs it.
///
/// Conformances:
/// - `Scheduler`, so a test can pass it where a scheduler is expected.
@GenerateSpies
private final class SpyScheduler: Scheduler {
    @Spied func schedule(_ work: @escaping @Sendable () -> Void)
}

/// Tells the time, for code in other modules too.
///
/// Requirements:
/// - `AnyObject`, because one clock is shared by everything that reads it.
@GenerateSpies
@MainActor
public protocol PublicClock: AnyObject {
    /// The current time, in seconds.
    func now() -> Int
}

/// Writes lines to a file in this file only.
@GenerateSpies
private protocol FileLog {
    func write(_ line: String)
}

//
//  ActorDoubleRequirementsTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Which requirements of an actor double go to the actor behind it, which stay with the double, and
/// where the double runs.
@Suite("Requirements and executor of an actor double")
struct ActorDoubleRequirementsTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let harbour: WorkingHarbour
    private let double: SpyHarbour

    init() {
        harbour = WorkingHarbour()
        double = SpyHarbour(forwardingTo: harbour, inspect: 1, pilots: 2)
    }

    @Test("An autoclosure is evaluated for the actor")
    func autoclosureIsEvaluatedForTheActor() async {
        #expect(await double.describe("Ship " + "Ahoy") == "Ship Ahoy!")
    }

    @Test("A stream the actor makes comes back through the double")
    func streamOfTheActorComesBack() async {
        // `var` because adding each arrival changes it.
        var arrivals: [Int] = []
        for await arrival in await double.arrivals() {
            arrivals.append(arrival)
        }

        let sent = [1, 2, 3]
        #expect(arrivals == sent)
        #expect(double.arrivalsSpy.callCount == 1)
    }

    @Test("An async call changes the caller's inout argument to what the actor makes it")
    func inoutArgumentOfAnAsyncCallComesBack() async {
        // `var` because the call takes it inout.
        var label = "crate"

        await double.relabel(&label)

        #expect(label == "crate, relabelled")
        #expect(double.relabelSpy.callCount == 1)
    }

    @Test("A function the actor can't get answers from the double")
    func keptFunctionsStayWithTheDouble() async {
        // `var` because the call takes it inout.
        var name = "Ana"

        #expect(await double.inspect(then: { }) == 1)
        #expect(await double.pilots() == 2)
        await double.correct(&name)
        #expect(name == "Ana")
        #expect(double.correctSpy.callCount == 1)

        double.pilotsSpy.willReturn(20)
        #expect(await double.pilots() == 20)
    }

    @Test("A static function answers from the double's type, never the actor's, and takes a script")
    func staticFunctionStaysWithTheDouble() async throws {
        try await SpyHarbour.withFreshSpies {
            #expect(SpyHarbour.capacity() == 0)

            SpyHarbour.capacitySpy.willReturn(5)

            #expect(SpyHarbour.capacity() == 5)
            #expect(SpyHarbour.capacitySpy.callCount == 2)
        }
    }

    @Test("In front of an actor on the main actor's executor, the double's calls run there")
    func doubleRunsWhereItsActorRuns() async {
        let bell = MainBell()
        let double = SpyBell(forwardingTo: bell)

        #expect(await double.ring() == 1)
        #expect(await bell.rings == 1)
        #expect(double.ringSpy.callCount == 1)
    }

    @Test("A double that only awaits its fake may choose its own executor")
    func doubleThatAwaitsKeepsItsOwnExecutor() async {
        let double = SpySignal(forwardingTo: WorkingSignal())

        #expect(await double.send("Go") == "Sent Go")
        #expect(await double.isOnMain())
    }

    #if compiler(>=6.4)
        // Swift 6.4 is the first to expand a body macro on a subscript's `get`.
        @Test("A subscript that throws or is nonisolated gives the caller the actor's answer, or its typed error")
        func subscriptsReachTheActor() async throws {
            let double = SpyBerths(forwardingTo: WorkingBerths())

            #expect(double["Nefertiti"] == 9)
            #expect(try await double.ship(at: 1) == "Nefertiti")
            await #expect(throws: HarbourError.noBerth) {
                try await double.ship(at: 9)
            }
        }
    #endif
}

private enum HarbourError: Error, Equatable {
    case noBerth
}

// One function for each kind the actor gets or can't.
private protocol Harbour: Actor {
    static func capacity() -> Int
    func describe(_ text: @autoclosure () -> String) -> String
    func arrivals() -> AsyncStream<Int>
    func relabel(_ label: inout String) async
    func inspect(then body: @Sendable () throws -> Void) rethrows -> Int
    func correct(_ name: inout String)
    @MainActor func pilots() -> Int
}

@GenerateSpies(forwardingTo: (any Harbour).self)

private actor SpyHarbour: Harbour {
    @Spied static func capacity() -> Int
    @Spied func describe(_ text: @autoclosure () -> String) -> String
    @Spied func arrivals() -> AsyncStream<Int>
    @Spied func relabel(_ label: inout String) async
    @Spied func inspect(then body: @Sendable () throws -> Void) rethrows -> Int
    @Spied func correct(_ name: inout String)
    @Spied @MainActor func pilots() -> Int
}

// A harbour that works, whose answers a test tells from the ones the double keeps.
private actor WorkingHarbour: Harbour {
    static func capacity() -> Int {
        100
    }

    func describe(_ text: @autoclosure () -> String) -> String {
        text() + "!"
    }

    func arrivals() -> AsyncStream<Int> {
        AsyncStream { continuation in
            for arrival in 1...3 {
                continuation.yield(arrival)
            }
            continuation.finish()
        }
    }

    func relabel(_ label: inout String) async {
        label += ", relabelled"
    }

    func inspect(then body: @Sendable () throws -> Void) rethrows -> Int {
        try body()
        return 100
    }

    func correct(_ name: inout String) {
        name = "changed by the actor"
    }

    @MainActor
    func pilots() -> Int {
        100
    }
}

// Rings, on its own actor.
private protocol Bell: Actor {
    func ring() -> Int
}

@GenerateSpies(forwardingTo: (any Bell).self)

private actor SpyBell: Bell {
    // The macro can't tell which branch of an `#if` is built, so one in a branch that isn't is no
    // reason to refuse the double.
    #if UNDERSTUDY_BELL_HAS_ITS_OWN_EXECUTOR
        nonisolated var unownedExecutor: UnownedSerialExecutor {
            MainActor.sharedUnownedExecutor
        }
    #endif

    @Spied func ring() -> Int
}

// A bell that runs on the main actor's executor.
private actor MainBell: Bell {
    // `var` because `ring` changes it.
    private(set) var rings: Int

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        MainActor.sharedUnownedExecutor
    }

    init() {
        rings = 0
    }

    func ring() -> Int {
        // Stops the test anywhere but on the main actor's executor.
        MainActor.preconditionIsolated()
        rings += 1
        return rings
    }
}

// Sends words, from any type.
private protocol Signal {
    func send(_ word: String) async -> String
}

@GenerateSpies(forwardingTo: (any Signal).self)

private actor SpySignal: Signal {
    nonisolated var unownedExecutor: UnownedSerialExecutor {
        MainActor.sharedUnownedExecutor
    }

    @Spied func send(_ word: String) async -> String

    // Stops the test anywhere but on the main actor's executor.
    func isOnMain() -> Bool {
        MainActor.preconditionIsolated()
        return true
    }
}

private struct WorkingSignal: Signal {
    func send(_ word: String) async -> String {
        "Sent \(word)"
    }
}

#if compiler(>=6.4)
    // Names the ship at each berth, and gives the length of a name, on an actor.
    private protocol Berths: Actor {
        subscript(berth: Int) -> String { get throws(HarbourError) }

        nonisolated subscript(name: String) -> Int { get }
    }

    extension Berths {
        // Reads a berth on the actor, as the protocol allows.
        func ship(at berth: Int) throws(HarbourError) -> String {
            try self[berth]
        }
    }

    @GenerateSpies(forwardingTo: (any Berths).self)

    private actor SpyBerths: Berths {
        subscript(berth: Int) -> String {
            @Spied get throws(HarbourError) { }
        }

        nonisolated subscript(name: String) -> Int {
            @Spied get { }
        }
    }

    // Berths that work.
    private actor WorkingBerths: Berths {
        subscript(berth: Int) -> String {
            get throws(HarbourError) {
                guard berth == 1 else {
                    throw .noBerth
                }
                return "Nefertiti"
            }
        }

        nonisolated subscript(name: String) -> Int {
            name.count
        }
    }
#endif

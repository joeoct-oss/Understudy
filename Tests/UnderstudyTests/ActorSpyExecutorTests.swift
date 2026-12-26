//
//  ActorSpyExecutorTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Where the spy of an actor protocol runs: on the executor of the actor it stands in front of, so
/// the two never run at once, or on one of its own.
@Suite("Actor spies run where their working actor runs")
struct ActorSpyExecutorTests {
    @Test("Calls to the spy and straight to the actor, made at once, lose nothing")
    func callsToTheSpyAndTheActorNeverRunAtOnce() async {
        let tally = WorkingTally()
        let double = TallyingSpy(forwardingTo: tally)

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<1000 {
                group.addTask {
                    await double.add(1)
                }
                group.addTask {
                    await tally.add(1)
                }
            }
        }

        #expect(await tally.total == 2000)
        #expect(await double.total == 2000)
        #expect(double.addSpy.callCount == 1000)
    }

    @Test("In front of an actor on the main actor's executor, the spy's calls run there")
    func actorOnItsOwnExecutorTakesTheSpyThere() async {
        let tally = MainTally()
        let double = TallyingSpy(forwardingTo: tally)

        await double.add(5)

        #expect(await double.total == 5)
        #expect(await tally.hasAddedOnMain)
    }

    @Test("A spy in front of another spy reaches the actor behind both")
    func spyInFrontOfASpyReachesTheActor() async {
        let tally = WorkingTally()
        let inner = TallyingSpy(forwardingTo: tally)
        let outer = TallyingSpy(forwardingTo: inner)

        await outer.add(3)

        #expect(await tally.total == 3)
        #expect(inner.addSpy.callCount == 1)
        #expect(outer.addSpy.callCount == 1)
    }

    @Test("A spy with no actor behind it answers and records calls from many tasks")
    func spyWithNoActorBehindItWorksAsBefore() async {
        let double = TallyingSpy(total: 7)

        await withTaskGroup(of: Void.self) { group in
            for amount in 0..<500 {
                group.addTask {
                    await double.add(amount)
                }
            }
        }

        #expect(double.addSpy.callCount == 500)
        #expect(await double.total == 7)
    }

    @Test("A held call reaches the actor once the test resumes it, and others go on meanwhile")
    func heldCallReachesTheActorOnceResumed() async {
        let tally = WorkingTally()
        let double = TallyingSpy(forwardingTo: tally)
        let held = double.settleSpy.holdNextCall()

        async let settling = double.settle(10)
        // Checked with no throw: a test that ended here would leave the call held.
        #expect(await held.arrived(within: callWindow) == 10)
        await double.add(1)
        #expect(await tally.total == 1)
        held.resumeWithScriptedAnswer()

        #expect(await settling == 11)
        #expect(await tally.total == 11)
    }
}

// Adds amounts to a total, on its own actor.
@GenerateSpies
private protocol Tallying: Actor {
    var total: Int { get }

    func add(_ amount: Int)
    func settle(_ amount: Int) async -> Int
}

private actor WorkingTally: Tallying {
    // `var` because `add` changes it.
    private(set) var total: Int

    init() {
        total = 0
    }

    func add(_ amount: Int) {
        total += amount
    }

    func settle(_ amount: Int) async -> Int {
        total += amount
        return total
    }
}

// A tally that runs on the main actor's executor.
private actor MainTally: Tallying {
    // `var` because `add` changes it.
    private(set) var total: Int
    // `var` because `add` sets it.
    private(set) var hasAddedOnMain: Bool

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        MainActor.sharedUnownedExecutor
    }

    init() {
        total = 0
        hasAddedOnMain = false
    }

    func add(_ amount: Int) {
        // Stops the test anywhere but on the main actor's executor.
        MainActor.preconditionIsolated()
        hasAddedOnMain = true
        total += amount
    }

    func settle(_ amount: Int) async -> Int {
        total + amount
    }
}

//
//  AsyncControlTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// A test controls async calls: it holds one until it resumes it, and waits for calls made from
/// other tasks.
@Suite("Holding and waiting for calls")
struct AsyncControlTests {
    // The error the tests script.
    //
    // Conformances:
    // - `Error`, so a spy can throw it.
    // - `Equatable`, so a test can check which error came out.
    private enum LoadError: Error, Equatable {
        case offline
    }

    // How long a test waits for something that must not happen.
    private static let shortWait = 0.05

    // How many times a test that races waits against calls runs.
    private static let raceRuns = 200

    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let spy: Spy<Int, String>

    init() {
        spy = Spy<Int, String>(returning: "scripted")
    }

    @Test("A held call waits until the test resumes it, then returns what the test gave")
    func heldCallWaitsUntilTheTestResumesIt() async {
        let returned = Spy<String, Void>()
        let held = spy.holdNextCall()

        let task = Task {
            returned(await spy.respond(to: 7))
        }
        let input = await held.arrived(within: callWindow)
        let returnedWhileHeld = returned.wasCalled
        held.resume(returning: "held")
        await task.value

        let expected = ["held"]
        #expect(input == 7)
        #expect(!returnedWhileHeld)
        #expect(returned.calls == expected)
    }

    @Test("Every task waiting for a held call sees its input")
    func everyTaskWaitingForAHeldCallSeesIt() async {
        let recordingSpy = Spy<Int, Void>()
        let held = recordingSpy.holdNextCall()

        async let first = held.arrived(within: callWindow)
        async let second = held.arrived(within: callWindow)
        let task = Task {
            await recordingSpy.respond(to: 4)
        }
        let inputs = await [first, second]
        held.resume(returning: ())
        await task.value

        let expected: [Int?] = [4, 4]
        #expect(inputs == expected)
    }

    @Test("A held call's input can be asked for again and again once it arrived")
    func heldCallShowsItsInputAgain() async {
        let held = spy.holdNextCall()

        let task = Task {
            await spy.respond(to: 7)
        }
        let input = await held.arrived(within: callWindow)
        let inputsAgain = [await held.arrived(within: callWindow), await held.arrived(within: callWindow)]
        held.resume(returning: "held")

        let expected = [7, 7]
        #expect(input == 7)
        #expect(inputsAgain == expected)
        #expect(await task.value == "held")
    }

    @Test("A held call can be resumed with the spy's scripted answer")
    func heldCallCanGiveItsScriptedAnswer() async {
        let noInputSpy = Spy<Void, String>(returning: "scripted")
        let held = noInputSpy.holdNextCall()

        let task = Task {
            await noInputSpy.respond(to: ())
        }
        _ = await held.arrived(within: callWindow)
        held.resumeWithScriptedAnswer()
        let answer = await task.value

        #expect(answer == "scripted")
    }

    @Test("A call resumed before it arrives returns at once with that answer")
    func callResumedBeforeItArrivesReturnsAtOnce() async {
        let held = spy.holdNextCall()

        held.resume(returning: "early")
        let answer = await spy.respond(to: 1)

        #expect(answer == "early")
    }

    @Test("Only the first resume of a held call counts")
    func onlyTheFirstResumeCounts() async {
        let held = spy.holdNextCall()

        held.resume(returning: "first")
        held.resume(returning: "second")
        let answer = await spy.respond(to: 1)

        #expect(answer == "first")
    }

    @Test("A resume after the held call has returned changes nothing")
    func aResumeAfterTheCallReturnedChangesNothing() async {
        let held = spy.holdNextCall()

        held.resume(returning: "first")
        let first = await spy.respond(to: 1)
        held.resume(returning: "late")
        let second = await spy.respond(to: 2)

        #expect(first == "first")
        #expect(second == "scripted")
    }

    @Test("Holding applies to one call, and later calls get the scripted answer")
    func holdingAppliesToOneCallAndOthersAnswerAtOnce() async {
        let held = spy.holdNextCall()
        held.resume(returning: "held")

        let first = await spy.respond(to: 1)
        let second = await spy.respond(to: 2)

        let expected = [1, 2]
        #expect(first == "held")
        #expect(second == "scripted")
        #expect(spy.calls == expected)
    }

    @Test("A held call on a throwing spy can be resumed with an error or an answer")
    func throwingHeldCallCanThrowOrReturn() async throws {
        let loader = ThrowingSpy<String, Int>(returning: 0)
        let failing = loader.holdNextCall()
        let succeeding = loader.holdNextCall()

        failing.resume(throwing: LoadError.offline)
        succeeding.resume(returning: 3)

        await #expect(throws: LoadError.offline) {
            try await loader.respond(to: "a")
        }
        let answer = try await loader.respond(to: "b")
        #expect(answer == 3)
    }

    @Test("Waiting for a held call that never arrives gives nil")
    func heldCallThatNeverArrivesGivesNothing() async {
        let recordingSpy = Spy<Int, Void>()
        let held = recordingSpy.holdNextCall()

        let input = await held.arrived(within: Self.shortWait)

        #expect(input == nil)
    }

    @Test("nextCall gives the input of a call made from another task")
    func nextCallSeesAnAsyncCallFromAnotherTask() async {
        let recordingSpy = Spy<Int, Void>()
        Task {
            await recordingSpy.respond(to: 5)
        }
        let input = await recordingSpy.nextCall(within: callWindow)

        #expect(input == 5)
    }

    @Test("nextCall gives every call once, in order, even calls made before waiting")
    func nextCallGivesEveryCallOnceInOrderEvenIfMadeBeforeWaiting() async {
        let loader = ThrowingSpy<String, Int>(returning: 0)
        _ = try? loader("a")
        _ = try? loader("b")

        let first = await loader.nextCall(within: callWindow)
        let second = await loader.nextCall(within: callWindow)
        let third = await loader.nextCall(within: Self.shortWait)

        #expect(first == "a")
        #expect(second == "b")
        #expect(third == nil)
    }

    @Test("A call made after a wait ran out goes to the next wait")
    func callAfterAWaitRanOutGoesToTheNextWait() async {
        let recordingSpy = Spy<Int, Void>()
        let missed = await recordingSpy.nextCall(within: Self.shortWait)
        recordingSpy(1)
        let next = await recordingSpy.nextCall(within: callWindow)

        #expect(missed == nil)
        #expect(next == 1)
    }

    // The wait and the call race, so the call may come before or during the wait. The test runs
    // them many times, so both cases happen.
    @Test("A call made from another task is given to one wait only, and a later wait gets the next")
    func callDuringAWaitIsGivenOnce() async {
        for _ in 1...Self.raceRuns {
            let spyForThisRun = Spy<Int, Void>()

            Task {
                spyForThisRun(1)
            }
            let first = await spyForThisRun.nextCall(within: callWindow)
            Task {
                spyForThisRun(2)
            }
            let second = await spyForThisRun.nextCall(within: callWindow)

            #expect(first == 1)
            #expect(second == 2)
        }
    }

    // The waits and the calls race, so the calls may come before, between or after the waits
    // start. The test runs them many times, so each case happens.
    @Test("Two waits started together each get a call of their own, whenever the calls come")
    func twoWaitsAtOnceEachGetTheirOwnCall() async {
        for _ in 1...Self.raceRuns {
            let spyForThisRun = Spy<Int, Void>()

            async let first = spyForThisRun.nextCall(within: callWindow)
            async let second = spyForThisRun.nextCall(within: callWindow)
            Task {
                spyForThisRun(1)
                spyForThisRun(2)
            }
            let inputs: Set = await [first, second]

            let expected: Set<Int?> = [1, 2]
            #expect(inputs == expected)
        }
    }
}

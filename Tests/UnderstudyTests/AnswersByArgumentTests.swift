//
//  AnswersByArgumentTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Dispatch
import Testing
import Understudy

/// A spy answers the calls a test names by their argument, in front of its other answers.
@Suite("Answers by argument")
struct AnswersByArgumentTests {
    // How many tasks script and call at once.
    private static let concurrentTaskCount = 1_000

    @Test("An answer for one argument answers that argument and no other")
    func answerForOneArgument() {
        let spy = Spy<Int, String>(returning: "standing")

        spy.willReturn("lamp", for: 1)
        let matched = spy(1)
        let other = spy(2)

        #expect(matched == "lamp")
        #expect(other == "standing")
    }

    @Test("An answer for a condition answers every argument it accepts")
    func answerForACondition() {
        let spy = Spy<Int, String>(returning: "standing")

        spy.willReturn("large", when: { productID in productID > 100 })
        let answers = [101, 5, 500].map { productID in spy(productID) }

        let expected = ["large", "standing", "large"]
        #expect(answers == expected)
    }

    @Test("The newest answer by argument that matches wins")
    func newestMatchingAnswerWins() {
        let spy = Spy<Int, String>(returning: "standing")

        spy.willReturn("one", for: 1)
        spy.willReturn("small", when: { productID in productID < 10 })
        spy.willReturn("two", for: 2)
        let answers = [1, 2, 3].map { productID in spy(productID) }

        let expected = ["small", "two", "small"]
        #expect(answers == expected)
    }

    @Test("A call no answer by argument matches gets the queued answers, then the standing one")
    func unmatchedCallsGetTheQueueThenTheStandingAnswer() {
        let spy = Spy<Int, String>(returning: "standing")

        spy.willReturnNext("first", then: "second")
        spy.willReturn("matched", for: 1)
        let answers = [2, 1, 3, 4].map { productID in spy(productID) }

        let expected = ["first", "matched", "second", "standing"]
        #expect(answers == expected)
    }

    @Test("Answers for every later call drop the answers by argument scripted before them")
    func everyCallAnswersDropAnswersByArgument() {
        let returning = Spy<Int, String>(returning: "standing")
        let answering = Spy<Int, String>(returning: "standing")

        returning.willReturn("matched", for: 1)
        returning.willReturn("every")
        answering.willReturn("matched", for: 1)
        answering.willAnswer { productID in "computed \(productID)" }
        returning.willReturn("after", for: 2)

        #expect(returning(1) == "every")
        #expect(returning(2) == "after")
        #expect(answering(1) == "computed 1")
    }

    @Test("Reset keeps the answers by argument")
    func resetKeepsAnswersByArgument() {
        let spy = Spy<Int, String>(returning: "standing")
        spy.willReturn("matched", for: 1)
        _ = spy(1)

        spy.reset()
        let answer = spy(1)

        #expect(answer == "matched")
        #expect(spy.callCount == 1)
    }

    @Test("A throwing spy throws for one argument and returns for another")
    func throwingSpyAnswersByArgument() throws {
        let spy = ThrowingSpy<Int, String>(returning: "standing")

        spy.willThrow(LookupError.locked, for: 1)
        spy.willReturn("open", for: 2)
        spy.willThrow(LookupError.missing, when: { productID in productID > 100 })
        spy.willReturn("cheap", when: { productID in productID < 0 })

        #expect(throws: LookupError.locked) {
            try spy(1)
        }
        #expect(throws: LookupError.missing) {
            try spy(101)
        }
        #expect(try spy(2) == "open")
        #expect(try spy(-1) == "cheap")
        #expect(try spy(3) == "standing")
    }

    @Test("A throwing spy's answers for every later call drop its answers by argument")
    func throwingEveryCallAnswersDropAnswersByArgument() throws {
        let spy = ThrowingSpy<Int, String>(returning: "standing")
        spy.willReturn("matched", for: 1)
        spy.willThrow(LookupError.locked)
        let throwing = ThrowingSpy<Int, String>(returning: "standing")
        throwing.willReturn("matched", for: 1)
        throwing.willAnswer { productID in "computed \(productID)" }
        let returning = ThrowingSpy<Int, String>(returning: "standing")
        returning.willThrow(LookupError.missing, for: 1)
        returning.willReturn("every")

        #expect(throws: LookupError.locked) {
            try spy(1)
        }
        #expect(try throwing(1) == "computed 1")
        #expect(try returning(1) == "every")
    }

    @Test("A queued result is for the calls no answer by argument names")
    func throwingQueueIsForUnmatchedCalls() throws {
        let spy = ThrowingSpy<Int, String>(returning: "standing")

        spy.willGiveNext(.success("queued"))
        spy.willThrow(LookupError.locked, for: 1)

        #expect(throws: LookupError.locked) {
            try spy(1)
        }
        #expect(try spy(2) == "queued")
        #expect(try spy(3) == "standing")
    }

    @Test("A held call resumed with its scripted answer gets the answer by argument")
    func heldCallGetsTheAnswerByArgument() async throws {
        let spy = Spy<Int, String>(returning: "standing")
        let throwing = ThrowingSpy<Int, String>(returning: "standing")
        spy.willReturn("matched", for: 7)
        throwing.willThrow(LookupError.locked, for: 7)
        let held = spy.holdNextCall()
        let heldThrowing = throwing.holdNextCall()

        let task = Task {
            await spy.respond(to: 7)
        }
        let throwingTask = Task {
            try await throwing.respond(to: 7)
        }
        let heldInput = await held.arrived()
        let heldThrowingInput = await heldThrowing.arrived()
        held.resumeWithScriptedAnswer()
        heldThrowing.resumeWithScriptedAnswer()

        #expect(heldInput == 7)
        #expect(heldThrowingInput == 7)
        #expect(await task.value == "matched")
        await #expect(throws: LookupError.locked) {
            try await throwingTask.value
        }
    }

    @Test("A call that isn't async leaves the hold for the next async call, with answers by argument too")
    func callThatIsNotAsyncLeavesTheHold() async throws {
        let spy = Spy<Int, String>(returning: "standing")
        let throwing = ThrowingSpy<Int, String>(returning: "standing")
        spy.willReturn("matched", for: 7)
        throwing.willReturn("matched", for: 7)
        let held = spy.holdNextCall()
        let heldThrowing = throwing.holdNextCall()

        let answer = spy(7)
        let throwingAnswer = try throwing(7)
        let task = Task {
            await spy.respond(to: 8)
        }
        let throwingTask = Task {
            try await throwing.respond(to: 8)
        }
        let heldInput = await held.arrived()
        let heldThrowingInput = await heldThrowing.arrived()
        held.resumeWithScriptedAnswer()
        heldThrowing.resumeWithScriptedAnswer()

        #expect(answer == "matched")
        #expect(throwingAnswer == "matched")
        #expect(heldInput == 8)
        #expect(heldThrowingInput == 8)
        #expect(await task.value == "standing")
        #expect(try await throwingTask.value == "standing")
    }

    @Test("A call answered by argument still reaches the spy's watchers")
    func callAnsweredByArgumentIsWatched() {
        let spy = Spy<Int, String>(returning: "standing")
        let order = CallOrder()
        order.watch(spy, as: "product")
        spy.willReturn("matched", for: 1)

        let answer = spy(1)

        let expectedNames = ["product"]
        #expect(answer == "matched")
        #expect(order.names == expectedNames)
    }

    @Test("Queued answers go to the calls no answer by argument names, in the order the spy records them")
    func queuedAnswersFollowTheRecordedOrder() {
        let spy = Spy<Int, String>(returning: "standing")
        let delivered = Spy<String, Void>()
        let slowConditionStarted = DispatchSemaphore(value: 0)
        let fastCallReturned = DispatchSemaphore(value: 0)
        let slowCallReturned = DispatchSemaphore(value: 0)
        spy.willReturnNext("first", then: "second")
        spy.willReturn(
            "never",
            when: { productID in
                if productID == 1 {
                    slowConditionStarted.signal()
                    fastCallReturned.wait()
                }
                return false
            }
        )

        DispatchQueue.global().async {
            delivered(spy(1))
            slowCallReturned.signal()
        }
        slowConditionStarted.wait()
        delivered(spy(2))
        fastCallReturned.signal()
        slowCallReturned.wait()

        let expectedCalls = [2, 1]
        let expectedAnswers = ["first", "second"]
        #expect(spy.calls == expectedCalls)
        #expect(delivered.calls == expectedAnswers)
    }

    @Test("A condition that reads the spy doesn't deadlock")
    func conditionMayReadTheSpy() {
        let spy = Spy<Int, String>(returning: "standing")

        spy.willReturn("first call", when: { _ in spy.callCount == 0 })
        let first = spy(1)
        let second = spy(1)

        #expect(first == "first call")
        #expect(second == "standing")
    }

    @Test("Answers by argument scripted and called from many tasks at once stay whole")
    func answersByArgumentAreThreadSafe() async {
        let spy = Spy<Int, Int>(returning: -1)

        let answers = await withTaskGroup(of: Int.self) { group in
            for productID in 0..<Self.concurrentTaskCount {
                group.addTask {
                    spy.willReturn(productID, for: productID)
                    return spy(productID)
                }
            }
            // `var` because each finished task adds its answer.
            var collected: [Int] = []
            for await answer in group {
                collected.append(answer)
            }
            return collected
        }

        #expect(answers.sorted() == Array(0..<Self.concurrentTaskCount))
        #expect(spy.callCount == Self.concurrentTaskCount)
    }

    @Test("Generated static, subscript and several-parameter spies answer by argument")
    func generatedSpiesAnswerByArgument() async throws {
        try await PriceListSpy.withFreshSpies {
            let prices = PriceListSpy()
            PriceListSpy.currencySpy.willReturn("EUR", for: "de")
            prices.subscriptSpy.willReturn(12, for: 3)
            prices.discountSpy.willReturn(50, when: { order in order.productID == 3 && order.isMember })

            #expect(PriceListSpy.currency(for: "de") == "EUR")
            #expect(PriceListSpy.currency(for: "us") == "")
            #expect(prices[3] == 12)
            #expect(prices[4] == 0)
            #expect(prices.discount(productID: 3, isMember: true) == 50)
            #expect(prices.discount(productID: 3, isMember: false) == 0)
        }
    }
}

/// Why a product lookup fails.
///
/// Conformances:
/// - `Error`, so a throwing spy can throw it and a test can expect it.
private enum LookupError: Error {
    /// The product can't be sold.
    case locked
    /// No product has the id.
    case missing
}

/// Prices products, through a static function, a subscript and a function with two parameters.
@GenerateSpies
private protocol PriceList {
    static func currency(for region: String) -> String

    subscript(productID: Int) -> Int { get }

    func discount(productID: Int, isMember: Bool) -> Int
}

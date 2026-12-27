//
//  StopMessageTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

// Exit tests need Swift 6.2 in its own language mode, where a key path is Sendable, and a platform
// that can start a process.
#if swift(>=6.2) && (os(macOS) || os(Linux))
    /// A double scripted with something its requirement can't give back stops the test process,
    /// and the last thing it prints names the spy, what it was given and what was asked for. Each
    /// test runs the call in a process of its own and reads what that process printed.
    @Suite("A double scripted with the wrong type stops, naming the spy and both types")
    struct StopMessageTests {
        /// What a test reads from the stopped process: what it printed as errors.
        private static let errorOutput: [any PartialKeyPath<ExitTest.Result> & Sendable] = [\.standardErrorContent]

        @Test("A generic answer of the wrong type stops, naming the spy, the answer's type and the caller's")
        func genericAnswerOfTheWrongTypeStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let shelf = ShelfSpy(item: "a title")

                let _: Int = shelf.item(at: 1)
            }

            #expect(printed(by: stopped).contains("@GenerateSpies: itemSpy answered String, not Int"))
        }

        @Test("A typed throws function given another error type stops, naming the spy and both types")
        func typedThrowsFunctionWithAnotherErrorTypeStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let gate = GateSpy()
                gate.openSpy.willThrow(UnrelatedError())

                _ = try? gate.open(with: "a badge")
            }

            #expect(printed(by: stopped).contains("@GenerateSpies: openSpy threw UnrelatedError, not GateError"))
        }

        @Test("A typed throws subscript given another error type stops, naming the spy and both types")
        func typedThrowsSubscriptWithAnotherErrorTypeStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let gate = GateSpy()
                gate.subscriptSpy.willThrow(UnrelatedError())

                _ = try? gate[1]
            }

            #expect(printed(by: stopped).contains("@GenerateSpies: subscriptSpy threw UnrelatedError, not GateError"))
        }

        @Test("A typed throws init given another error type stops, naming the spy and both types")
        func typedThrowsInitWithAnotherErrorTypeStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                GateSpy.initSpy.willThrow(UnrelatedError())

                _ = try? GateSpy(floor: 2)
            }

            #expect(printed(by: stopped).contains("@GenerateSpies: initSpy threw UnrelatedError, not GateError"))
        }

        @Test("A function that throws its caller's error type, given another, stops naming the caller's type")
        func genericThrowsWithAnotherErrorTypeStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let shelf = ShelfSpy(item: "a title")
                shelf.lendSpy.willThrow(UnrelatedError())

                _ = try? shelf.lend("a title", failingWith: GateError.self)
            }

            #expect(printed(by: stopped).contains("@GenerateSpies: lendSpy threw UnrelatedError, not GateError"))
        }

        @Test("A caller's error type named error is still the type the stop message names")
        func genericThrowsNamedErrorStopsNamingTheCallersType() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let shelf = ShelfSpy(item: "a title")
                shelf.returnSpy.willThrow(UnrelatedError())

                _ = try? shelf.return("a title", failingWith: GateError.self)
            }

            #expect(printed(by: stopped).contains("@GenerateSpies: returnSpy threw UnrelatedError, not GateError"))
        }

        @Test("A call that can't wait for an async answer stops, saying how to call the spy")
        func callWithoutAwaitStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let titleSpy = Spy<Int, String>(returning: "a title")
                titleSpy.willAnswer { shelf in
                    await Task.yield()
                    return "the title on \(shelf)"
                }

                _ = titleSpy(1)
            }

            let message = printed(by: stopped)
            #expect(message.contains("a spy of Int scripted with an async answer was called without await"))
            #expect(message.contains("through 'await spy.respond(to:)'"))
        }

        @Test("A forwarding spy called for an answer it doesn't have stops, saying what to ask for")
        func forwardingSpyWithNoAnswerStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let titleSpy = Spy<Int, String>.forwarding()

                _ = titleSpy(1)
            }

            let message = printed(by: stopped)
            #expect(message.contains("a spy of Int that forwards was called for an answer it doesn't have"))
            #expect(message.contains("ask it for 'scriptedAnswer(to:)'"))
        }

        @Test("A spy told to forward in a double with no working fake stops, saying how to give it one")
        func forwardingWithNoFakeStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let shelf = ShelfSpy(item: "a title")
                shelf.itemSpy.willForward()

                let _: Int = shelf.item(at: 1)
            }

            #expect(printed(by: stopped).contains("its double has no working fake; create the double with 'init("))
        }

        @Test("A static spy told to forward in a double with no working type stops, saying how to give it one")
        func forwardingWithNoTypeStopsTheTest() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                DeskSpy.ownerSpy.willForward()

                _ = DeskSpy.owner()
            }

            let message = printed(by: stopped)
            #expect(message.contains("its double has no working type; give it one with 'forwardStatics(to:)'"))
        }

        @Test("A forwarding property spy read for a value stops, saying what to ask for")
        func forwardingPropertySpyWithNoValueStops() async {
            let stopped = await #expect(processExitsWith: .failure, observing: Self.errorOutput) {
                let titleSpy = PropertySpy<String>.forwarding()

                _ = titleSpy.value
            }

            let message = printed(by: stopped)
            #expect(message.contains("a property spy of String that forwards has no value of its own"))
            #expect(message.contains("scriptedValue()"))
        }

        /// What the stopped process printed as it stopped, or nothing when it didn't stop.
        private func printed(by stopped: ExitTest.Result?) -> String {
            String(bytes: stopped?.standardErrorContent ?? [], encoding: .utf8) ?? ""
        }
    }

    /// The error the gate's requirements say they throw.
    private struct GateError: Error { }

    /// An error no requirement in this file says it throws.
    private struct UnrelatedError: Error { }

    /// A gate whose every requirement throws one error type.
    @GenerateSpies
    private protocol Gate {
        init(floor: Int) throws(GateError)

        func open(with badge: String) throws(GateError)

        subscript(lane: Int) -> String { get throws(GateError) }
    }

    /// A desk whose type says who owns it.
    @GenerateSpies
    private protocol Desk {
        static func owner() -> String
    }

    /// A shelf that hands out an item as the type its caller asks for, and lends or takes one back
    /// with the error type its caller names, once named `error` as the caught error is.
    @GenerateSpies
    private protocol Shelf {
        func item<Item>(at place: Int) -> Item

        func lend<Failure: Error>(_ title: String, failingWith failure: Failure.Type) throws(Failure) -> String

        // swiftlint:disable:next generic_type_name - the lowercase name is the case under test
        func `return`<error: Error>(_ title: String, failingWith failure: error.Type) throws(error) -> String
    }
#endif

//
//  SpacedErrorTypeTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Doubles whose types have comments, backticks or parentheses in them: the macros read the
/// type, not how it's written.
@Suite("Doubles with types written in unusual ways")
struct SpacedErrorTypeTests {
    @Test("A requirement that throws Never, however written, is called with no try")
    func neverNeedsNoTry() {
        let box = StrongBoxSpy()
        let spyBox = SpyStrongBox()

        // The spies' types are the test too: one that threw would be a `ThrowingSpy`.
        let neverSpies: [Spy<Void, Void>] = [
            box.lockSpy, box.closeSpy, box.sealSpy, spyBox.lockSpy, spyBox.closeSpy, spyBox.sealSpy,
        ]
        for double in [box as any StrongBox, spyBox] {
            double.lock()
            double.close()
            double.seal()
        }

        #expect(neverSpies.allSatisfy { spy in spy.callCount == 1 })
    }

    @Test("A requirement that throws any Error, however written, throws the error the test scripts")
    func anyErrorIsThrownAsScripted() {
        let box = StrongBoxSpy()
        let spyBox = SpyStrongBox()
        for (spies, double) in [
            ([box.saveSpy, box.sendSpy, box.syncSpy], box as any StrongBox),
            ([spyBox.saveSpy, spyBox.sendSpy, spyBox.syncSpy], spyBox),
        ] {
            for spy in spies {
                spy.willThrow(Strongroom.JamError.stuck)
            }

            #expect(throws: Strongroom.JamError.stuck) { try double.save() }
            #expect(throws: Strongroom.JamError.stuck) { try double.send() }
            #expect(throws: Strongroom.JamError.stuck) { try double.sync() }
        }
    }

    @Test("An autoclosure that throws its function's error type, written another way, passes the error on")
    func autoclosureErrorIsPassedOn() {
        // Swift doesn't infer a closure literal's error type, so a function names it.
        func jammed() throws(Strongroom.JamError) -> String {
            throw .stuck
        }

        for double in [StrongBoxSpy() as any StrongBox, SpyStrongBox()] {
            #expect(throws: Strongroom.JamError.stuck) { try double.log(try jammed()) }
        }
    }

    @Test("A rethrows spy records a closure that throws Never with a comment in it, and doesn't call it")
    func closureThatThrowsNeverIsRecorded() throws {
        let box = StrongBoxSpy()
        let spyBox = SpyStrongBox()
        for (runSpy, double) in [(box.runSpy, box as any StrongBox), (spyBox.runSpy, spyBox)] {
            // `var` because the closure below counts each time it runs.
            var runs = 0
            double.run({ Issue.record("the spy called the work") }, then: { runs += 1 })
            #expect(runs == 0)

            let recorded = try #require(runSpy.lastCall)
            recorded()

            #expect(runs == 1)
        }
    }

    @Test("A stream that fails with any Error, with a comment in it, is fed by the test")
    func streamIsFed() async throws {
        let box = StrongBoxSpy()
        let spyBox = SpyStrongBox()
        for (feeds, double) in [(box.alarmsFeeds, box as any StrongBox), (spyBox.alarmsFeeds, spyBox)] {
            let alarms = double.alarms()
            let feed = try #require(feeds.last)
            feed.yield(4)
            feed.finish()

            let sum = try await alarms.reduce(0, +)

            #expect(sum == 4)
        }
    }

    @Test("A generic answer whose type has a comment in it comes back as the caller's type")
    func genericAnswerComesBackTyped() {
        let box = StrongBoxSpy()
        let spyBox = SpyStrongBox()
        let coins = ["old": 1]
        for (contentsSpy, double) in [(box.contentsSpy, box as any StrongBox), (spyBox.contentsSpy, spyBox)] {
            contentsSpy.willReturn(coins)

            let contents: [String: Int] = double.contents()

            #expect(contents == coins)
        }
    }

    @Test("A generic tuple, a generic Result and an inout tuple with comments in their types come back typed")
    func genericContainersComeBackTyped() throws {
        let tray = CoinTraySpy(pair: ("coin", 1), outcome: .success("note"))
        let spyTray = SpyCoinTray(pair: ("coin", 1), outcome: .success("note"))
        for (swapSpy, double) in [(tray.swapSpy, tray as any CoinTray), (spyTray.swapSpy, spyTray)] {
            swapSpy.willAnswerChanging { pair in pair.1 += 1 }

            let pair: (String, Int) = double.pair()
            let outcome: Result<String, Strongroom.JamError> = double.outcome()
            // `var` because the tray changes it.
            var swapped = ("stamp", 2)
            double.swap(&swapped)

            #expect(pair == ("coin", 1))
            #expect(try outcome.get() == "note")
            #expect(swapped == ("stamp", 3))
        }
    }

    @Test("A Never with its module, and any Error & Sendable in parentheses, get the spies of Never and any Error")
    func otherSpellingsAreRead() {
        let turnstile = TurnstileSpy()
        let spyTurnstile = SpyTurnstile()
        // The spies' types are the test too, as above.
        let neverSpies: [Spy<Void, Void>] = [
            turnstile.shutSpy, turnstile.haltSpy, spyTurnstile.shutSpy, spyTurnstile.haltSpy,
        ]
        for (passSpy, double) in [
            (turnstile.passSpy, turnstile as any Turnstile), (spyTurnstile.passSpy, spyTurnstile),
        ] {
            passSpy.willThrow(Strongroom.JamError.stuck)

            double.shut()
            double.halt()

            #expect(throws: Strongroom.JamError.stuck) { try double.pass() }
        }
        #expect(neverSpies.allSatisfy { spy in spy.callCount == 1 })
    }

    @Test("A generic metatype taken inout, written over two lines, is changed to the one the test scripts")
    func metatypeOverTwoLinesIsWrittenBack() {
        let turnstile = TurnstileSpy()
        let spyTurnstile = SpyTurnstile()
        for (upgradeSpy, double) in [
            (turnstile.upgradeSpy, turnstile as any Turnstile), (spyTurnstile.upgradeSpy, spyTurnstile),
        ] {
            upgradeSpy.willAnswerChanging { kind in kind = SeasonTicket.self }
            // `var` because the turnstile changes it.
            var kind: Ticket.Type = Ticket.self

            double.upgrade(&kind)

            #expect(kind == SeasonTicket.self)
        }
    }

    @Test("An init that throws Never, with a comment in it, is called with no try")
    func initNeedsNoTry() {
        _ = LatchSpy(key: 7)

        // The spy's type is the test too, as above.
        let initSpy: Spy<Int, Void> = LatchSpy.initSpy
        #expect(initSpy.lastCall == 7)
    }

    #if compiler(>=6.2)
        @Test("A function that throws its generic parameter, in parentheses, throws the caller's error type")
        func genericErrorInParenthesesIsThrown() {
            let vestibule = VestibuleSpy()
            let spyVestibule = SpyVestibule()
            for (openSpy, double) in [
                (vestibule.openSpy, vestibule as any Vestibule), (spyVestibule.openSpy, spyVestibule),
            ] {
                openSpy.willThrow(Strongroom.JamError.stuck)

                #expect(throws: Strongroom.JamError.stuck) {
                    try double.open(as: Strongroom.JamError.self)
                }
            }
        }
    #endif

    @Test("A subscript whose get throws Never, with a comment in it, is read with no try")
    func subscriptNeedsNoTry() {
        let drawer = RowDrawerSpy()
        drawer.subscriptSpy.willReturn(7)

        #expect(drawer[1] == 7)
    }
}

/// Holds an error, so that its name has two parts.
private enum Strongroom {
    /// Why a box won't open.
    ///
    /// Conformances:
    /// - `Error`, so a box can throw it.
    enum JamError: Error {
        case stuck
    }
}

/// Keeps things, with its types written in unusual ways.
@GenerateSpies
private protocol StrongBox {
    func lock() throws(Swift
        // The type in it.
        .Never)
    func close() throws(`Never`)
    func seal() throws((Never))
    func save() throws(any `Error`)
    func send() throws((any Error))
    func sync() throws(any Swift
        // The type in it.
        .Error)
    func log(
        _ text:
            @autoclosure () throws(Strongroom
            // The type in it.
            .JamError) -> String
    ) throws(Strongroom.JamError)
    func run(
        _ body: () throws -> Void,
        then done:
            @escaping () throws(Swift
            // The type in it.
            .Never) -> Void
    ) rethrows
    func alarms() -> AsyncThrowingStream<Int, any `Error`>

    func contents<Item>() -> [Swift
        // The type in it.
        .String: Item]
}

/// A box whose answers and errors the test scripts.
///
/// Conformances:
/// - `StrongBox`, so a test can pass it where a box is expected.
@GenerateSpies
private final class SpyStrongBox: StrongBox {
    @Spied func lock() throws(Swift
        // The type in it.
        .Never)
    @Spied func close() throws(`Never`)
    @Spied func seal() throws((Never))
    @Spied func save() throws(any `Error`)
    @Spied func send() throws((any Error))
    @Spied func sync() throws(any Swift
        // The type in it.
        .Error)
    @Spied func log(
        _ text:
            @autoclosure () throws(Strongroom
            // The type in it.
            .JamError) -> String
    ) throws(Strongroom
        .JamError)
    @Spied func run(
        _ body: () throws -> Void,
        then done:
            @escaping () throws(Swift
            // The type in it.
            .Never) -> Void
    )
        rethrows
    @Spied func alarms() -> AsyncThrowingStream<Int, any `Error`>

    @Spied func contents<Item>() -> [Swift
        // The type in it.
        .String: Item]
}

/// Answers with containers of a type its caller asks for.
@GenerateSpies
private protocol CoinTray {
    func pair<Item>() -> (
        // The type in it.
        Item,
        Int
    )
    func outcome<Item>()
        -> Result<
            // The type in it.
            Item, Strongroom.JamError
        >
    func swap<Item>(
        _ pair:
            inout (
                // The type in it.
                Item,
                Int
            )
    )
}

/// A tray whose answers the test scripts.
///
/// Conformances:
/// - `CoinTray`, so a test can pass it where a tray is expected.
@GenerateSpies
private final class SpyCoinTray: CoinTray {
    @Spied func pair<Item>() -> (
        // The type in it.
        Item,
        Int
    )
    @Spied func outcome<Item>()
        -> Result<
            // The type in it.
            Item, Strongroom.JamError
        >
    @Spied func swap<Item>(
        _ pair:
            inout (
                // The type in it.
                Item,
                Int
            )
    )
}

// Before Swift 6.2, a protocol can't have a function that throws its generic parameter.
#if compiler(>=6.2)
    /// Opens with the error type its caller asks for, written in parentheses.
    @GenerateSpies
    private protocol Vestibule {
        func open<Failure: Error>(as failure: Failure.Type) throws((Failure)) -> Int
    }

    /// A vestibule whose answers and errors the test scripts.
    ///
    /// Conformances:
    /// - `Vestibule`, so a test can pass it where a vestibule is expected.
    @GenerateSpies
    private final class SpyVestibule: Vestibule {
        @Spied func open<Failure: Error>(as failure: Failure.Type) throws((Failure)) -> Int
    }
#endif

/// A ticket, which a season ticket is too.
private class Ticket { }

/// A ticket for a whole season.
private final class SeasonTicket: Ticket { }

/// Lets people in, with its types written in more unusual ways.
@GenerateSpies
private protocol Turnstile {
    func shut() throws(Swift.`Never`)
    func halt() throws((Swift.Never))
    func pass() throws((any Error & Sendable))
    // swift-format joins the two lines with any other comment.
    // swift-format-ignore: NoBlockComments
    func upgrade<Pass>(
        _ kind:
            inout Pass /* The type in it,
            over two lines. */.Type
    )
}

/// A turnstile whose answers and errors the test scripts.
///
/// Conformances:
/// - `Turnstile`, so a test can pass it where a turnstile is expected.
@GenerateSpies
private final class SpyTurnstile: Turnstile {
    @Spied func shut() throws(Swift.`Never`)
    @Spied func halt() throws((Swift.Never))
    @Spied func pass() throws((any Error & Sendable))
    // swift-format joins the two lines with any other comment.
    // swift-format-ignore: NoBlockComments
    @Spied func upgrade<Pass>(
        _ kind:
            inout Pass /* The type in it,
            over two lines. */.Type
    )
}

/// Made with a key.
@GenerateSpies
private protocol Latch {
    init(key: Int) throws(Swift
        // The type in it.
        .Never)
}

/// Keeps things in rows.
@GenerateSpies
private protocol RowDrawer {
    subscript(row: Int) -> Int {
        get throws(Swift
            // The type in it.
            .Never)
    }
}

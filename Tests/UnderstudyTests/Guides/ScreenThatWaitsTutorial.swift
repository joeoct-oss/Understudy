//
//  ScreenThatWaitsTutorial.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

// The tutorial's files, in the order a reader writes them: the app's file
// first, then its tests'.

/// Where the screen asks how far an order is.
///
/// Requirements:
/// - `Sendable`, because the screen waits for
///   its answers without blocking the app.
public protocol OrderBoard: Sendable {
    /// What the kitchen says about the order.
    func status(ofOrder number: Int) async throws -> String
}

/// The screen a guest follows an order on.
@MainActor
public final class OrderScreen {
    // `var` because `refresh()` sets it.
    /// The line the guest reads.
    public private(set) var text: String
    // `var` because `refresh()` sets it.
    /// Whether the screen shows a spinner.
    public private(set) var isLoading: Bool
    private let number: Int
    private let board: any OrderBoard
    private let clock: any Clock<Duration>

    /// Opens the screen on one order.
    public init(
        number: Int,
        board: any OrderBoard,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        text = ""
        isLoading = false
        self.number = number
        self.board = board
        self.clock = clock
    }

    /// Asks the board once. Does nothing
    /// while an answer is on its way.
    public func refresh() async {
        guard !isLoading else {
            return
        }
        isLoading = true
        let line: String
        do {
            line = try await board.status(ofOrder: number)
        } catch {
            line = "No connection"
        }
        isLoading = false
        // A guest who left keeps the last line.
        if !Task.isCancelled {
            text = line
        }
    }

    /// Asks the board every 30 seconds
    /// until its task is cancelled.
    public func follow() async {
        while !Task.isCancelled {
            await refresh()
            try? await clock.sleep(for: .seconds(30))
        }
    }
}

/// The board the tests give the screen.
///
/// Conformances:
/// - `OrderBoard`, so a test passes it
///   in place of the real board.
@GenerateSpies
final class SpyOrderBoard: OrderBoard {
    @Spied func status(ofOrder number: Int) async throws -> String
}

@MainActor
@Suite("While the order screen loads")
struct OrderScreenLoadingTests {
    let board: SpyOrderBoard
    let screen: OrderScreen

    init() {
        board = SpyOrderBoard()
        screen = OrderScreen(number: 7, board: board)
    }

    @Test("The spinner shows until the board answers")
    func showsTheSpinner() async {
        let status = board.statusSpy.holdNextCall()
        async let refresh: Void = screen.refresh()

        let number = await status.arrived()
        #expect(number == 7)
        #expect(screen.isLoading)

        status.resume(returning: "In the oven")
        await refresh
        #expect(screen.text == "In the oven")
        #expect(!screen.isLoading)
    }

    @Test("A lost connection ends the spinner")
    func endsTheSpinnerOnAnError() async {
        let status = board.statusSpy.holdNextCall()
        async let refresh: Void = screen.refresh()
        await status.arrived()

        status.resume(
            throwing: URLError(.notConnectedToInternet)
        )
        await refresh

        #expect(screen.text == "No connection")
        #expect(!screen.isLoading)
    }
}

@MainActor
@Suite("While the order screen follows an order", .timeLimit(.minutes(1)))
struct OrderScreenFollowTests {
    let board: SpyOrderBoard
    let clock: TestClock
    let screen: OrderScreen

    init() {
        board = SpyOrderBoard()
        clock = TestClock()
        screen = OrderScreen(
            number: 7,
            board: board,
            clock: clock
        )
    }

    @Test("The screen asks again after 30 seconds")
    func asksAgain() async throws {
        async let _: Void = screen.follow()

        let first = await board.statusSpy.nextCall(within: 10)
        #expect(first == 7)

        try #require(
            await clock.waitForSleep(
                endingWithin: .seconds(30),
                within: 10
            )
        )
        await clock.advance(by: .seconds(30))
        let second = await board.statusSpy.nextCall(within: 10)
        #expect(second == 7)
    }

    @Test("The guest reads the same line until 30 seconds pass")
    func keepsTheLine() async throws {
        board.statusSpy.willGiveNext(
            .success("In the oven"),
            then: .success("On its way")
        )
        async let _: Void = screen.follow()
        try #require(
            await clock.waitForSleep(
                endingWithin: .seconds(30),
                within: 10
            )
        )

        await clock.advance(by: .seconds(29))

        #expect(screen.text == "In the oven")
    }
}

// Not a step of the tutorial: it holds what the screen does when its task is cancelled.
@MainActor
@Suite("When the guest leaves the order screen")
struct OrderScreenLeavingTests {
    let board: SpyOrderBoard

    init() {
        board = SpyOrderBoard()
    }

    @Test(
        "Leaving while the screen loads keeps the last line and ends the spinner",
        arguments: [
            Result<String, any Error>.success("On its way"),
            .failure(URLError(.notConnectedToInternet)),
            .failure(CancellationError()),
        ]
    )
    func keepsTheLastLine(whenTheBoardGives outcome: Result<String, any Error>) async {
        board.statusSpy.willReturn("In the oven")
        let screen = OrderScreen(number: 7, board: board)
        await screen.refresh()
        let status = board.statusSpy.holdNextCall()
        let refresh = Task { await screen.refresh() }
        await status.arrived()

        refresh.cancel()
        switch outcome {
        case .success(let line):
            status.resume(returning: line)
        case .failure(let error):
            status.resume(throwing: error)
        }
        await refresh.value

        #expect(screen.text == "In the oven")
        #expect(!screen.isLoading)
    }
}

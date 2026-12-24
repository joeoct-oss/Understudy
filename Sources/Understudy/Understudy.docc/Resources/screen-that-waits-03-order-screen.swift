//
//  screen-that-waits-03-order-screen.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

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

//
//  screen-that-waits-06-order-screen-loading-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Testing
import Understudy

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
}

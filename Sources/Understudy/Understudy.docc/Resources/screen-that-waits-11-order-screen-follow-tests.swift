//
//  screen-that-waits-11-order-screen-follow-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Testing
import Understudy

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

//
//  other-modules-06-chef-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain
import Restaurant
import Testing
import Understudy

@Suite("The chef")
struct ChefTests {
    let pantry: PantrySpy
    let chef: Chef

    init() {
        pantry = PantrySpy()
        chef = Chef(pantry: pantry)
    }

    @Test("An omelette takes three eggs out of the pantry")
    func takesTheEggs() async throws {
        pantry.amountSpy.willReturn(6)

        let dish = try await chef.makeOmelette()

        #expect(dish == "Omelette")
        #expect(pantry.takeSpy.lastCall?.count == 3)
        #expect(pantry.takeSpy.lastCall?.ingredient == "egg")
    }

    @Test("Without enough eggs the pantry stays as it is")
    func takesNothingWithoutEggs() async throws {
        pantry.amountSpy.willReturn(2)

        let dish = try await chef.makeOmelette()

        #expect(dish == "Not enough eggs")
        #expect(!pantry.takeSpy.wasCalled)
    }
}

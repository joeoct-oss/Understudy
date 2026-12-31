//
//  HashableSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The spy of a global-actor protocol that inherits `Hashable` or `Equatable` belongs to no actor
/// where it is compared, in a project with Approachable Concurrency on, which gives a global-actor
/// type's conformances to that actor.
@Suite("Hashable and Equatable spies with Approachable Concurrency")
struct HashableSpyTests {
    @Test("A main-actor protocol's Hashable spy goes into a set off the main actor")
    func mainActorHashableSpyIsComparedOffTheMainActor() async {
        let red = await RibbonSpy()
        let blue = await RibbonSpy()

        let ribbons: Set<RibbonSpy> = [red, blue, red]

        #expect(ribbons.count == 2)
        #expect(ribbons.contains(red))
    }

    @Test("A main-actor protocol's Equatable spy is compared off the main actor")
    func mainActorEquatableSpyIsComparedOffTheMainActor() async {
        let gold = await SealSpy()
        let wax = await SealSpy()
        let seals = [wax, gold]

        #expect(seals.firstIndex(of: gold) == 1)
        #expect(gold != wax)
    }
}

/// A ribbon a screen keeps in a set.
@MainActor
@GenerateSpies
protocol Ribbon: Hashable {
    func cut()
}

/// A seal a screen looks for in a list.
@MainActor
@GenerateSpies
protocol Seal: Equatable {
    func press()
}

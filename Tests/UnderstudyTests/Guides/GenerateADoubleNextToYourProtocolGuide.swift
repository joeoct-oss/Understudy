//
//  GenerateADoubleNextToYourProtocolGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Generate a double next to your protocol" article, as the article shows
/// them.
@Suite("Guide: generate a double next to your protocol")
struct GenerateADoubleNextToYourProtocolGuide {
    @Test("A protocol's spy takes its first answers when it is made")
    func protocolSpyTakesItsFirstAnswers() async {
        let clock = ClockSpy(now: 0)

        await clock.sleep(for: 1)

        #expect(clock.now == 0)
        #expect(clock.sleepSpy.callCount == 1)
    }

    @Test("A protocol with an associated type gets a generic spy")
    func associatedTypeGetsAGenericSpy() {
        let repository = RepositorySpy<Product>()
        repository.itemSpy.willReturn(.lamp)

        #expect(repository.item(id: 1) == .lamp)
    }

    @Test("A child protocol's spy answers its parent's requirements through the parent's spy")
    func childSpyAnswersThroughTheParentsSpy() {
        let child = ChildSpy(base: BaseSpy(ping: 3))
        #expect(child.ping() == 3)
        #expect(child.pingSpy.callCount == 1)  // read through the child
    }
}

@GenerateSpies
private protocol Clock {
    var now: Double { get }

    func sleep(for seconds: Double) async
}

/// A product in the shop.
///
/// Conformances:
/// - `Equatable`, so the repository can keep it as its item.
/// - `Sendable`, so a spy can keep it as an answer.
private enum Product: Equatable, Sendable {
    case lamp
}

@GenerateSpies
private protocol Repository {
    associatedtype Item: Equatable

    func item(id itemID: Int) -> Item?
}

@GenerateSpies
private protocol Base {
    func ping() -> Int
}

@GenerateSpies
private protocol Child: Base {
    func pong(_ value: String)
}

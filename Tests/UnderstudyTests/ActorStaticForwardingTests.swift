//
//  ActorStaticForwardingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// An actor's spy keeps a function that isn't `async` with an `inout` parameter, a `rethrows` one
/// and one that takes a metatype. A static one is on no actor, so nothing keeps it.
@Suite("An actor protocol's static spies stand in front of a working type")
struct ActorStaticForwardingTests {
    @Test("Shapes that stay with an actor's spy when they are the actor's own reach the type when they are static")
    func actorStaticsOfAnyShapeReachTheType() async throws {
        try await EtcherSpy.withFreshSpies {
            EtcherSpy.forwardStatics(to: WorkingEtcher.self)
            // `var` because the type changes it in place.
            var name = "brass"
            EtcherSpy.polish(&name)
            // `var` because the closure adds each name it is handed.
            var seen: [String] = []
            EtcherSpy.each { found in seen.append(found) }
            let expected = ["plate"]
            EtcherSpy.depth = 6

            #expect(name == "brass, polished")
            #expect(seen == expected)
            #expect(EtcherSpy.make(String.self) == "etched")
            #expect(EtcherSpy.depth == 3)
            #expect(EtcherSpy.polishSpy.callCount == 1)
        }
    }
}

@GenerateSpies
private protocol Etcher: Actor {
    static var depth: Int { get set }

    static func polish(_ name: inout String)
    static func each(_ body: (String) throws -> Void) rethrows
    static func make<Item: Sendable>(_ type: Item.Type) -> Item?
}

private actor WorkingEtcher: Etcher {
    // Settable as the protocol asks, and always three, so it holds nothing two tests could share.
    static var depth: Int {
        get { 3 }
        set { _ = newValue }
    }

    static func polish(_ name: inout String) {
        name += ", polished"
    }

    static func each(_ body: (String) throws -> Void) rethrows {
        try body("plate")
    }

    static func make<Item: Sendable>(_: Item.Type) -> Item? {
        "etched" as? Item
    }
}

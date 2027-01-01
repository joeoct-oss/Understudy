//
//  MoveFromVersionOneGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

import Testing
import Understudy
import UnderstudyHTTP
import XCTest

/// Where a newsletter's letters go.
@GenerateSpies
private protocol Mailbox {
    func deliver(_ letter: String)
}

/// A newsletter that sends one letter.
private struct Newsletter {
    let mailbox: any Mailbox

    func send() {
        mailbox.deliver("News")
    }
}

/// The XCTest example of the "Move from 1.x to 2.0" guide, as the guide shows it.
final class NewsletterTests: XCTestCase {
    func testSendsOneLetter() {
        let mailbox = MailboxSpy()
        mailbox.deliverSpy.expect(times: 1)

        Newsletter(mailbox: mailbox).send()

        mailbox.deliverSpy.verify()
    }
}

/// Sells tickets, on an actor.
@GenerateSpies
private protocol TicketOffice: Actor {
    /// Sells as many of `tickets` as it has, and leaves the rest in it.
    func take(_ tickets: inout Int) -> Int
}

/// A ticket office with two tickets left.
///
/// Conformances:
/// - `TicketOffice`, so the spy can stand in front of it.
private actor WorkingTicketOffice: TicketOffice {
    func take(_ tickets: inout Int) -> Int {
        let sold = min(tickets, 2)
        tickets -= sold
        return sold
    }
}

/// A radio with a volume.
private protocol Radio: AnyObject {
    var volume: Int { get set }
}

/// A radio that works.
///
/// Conformances:
/// - `Radio`, so the double can stand in front of it.
private final class KitchenRadio: Radio {
    // `var` because the protocol lets the app turn the volume.
    var volume: Int

    init(volume: Int) {
        self.volume = volume
    }
}

/// The radio's double, written by hand.
///
/// Conformances:
/// - `Radio`, so a test passes it where a radio is expected.
private final class SpyRadio: Radio {
    let volumeSpy: PropertySpy<Int>
    private let radio: KitchenRadio

    var volume: Int {
        get {
            volumeSpy.scriptedValue() ?? radio.volume
        }
        set {
            if volumeSpy.shouldForwardSet(of: newValue) {
                radio.volume = newValue
            }
        }
    }

    init(forwardingTo radio: KitchenRadio) {
        volumeSpy = .forwarding()
        self.radio = radio
    }
}

/// A double with a static spy, written by hand.
///
/// Conformances:
/// - `StaticSpies`, so each test can run with a spy of its own.
enum SpyLighthouse: StaticSpies {
    @TaskLocal static var flashesSpy = Spy<Void, Int>(returning: 0)

    static let withFreshSpies: FreshSpiesRun = runWithFreshSpies

    private nonisolated(nonsending) static func runWithFreshSpies(
        _ test: nonisolated(nonsending) () async throws -> Void
    ) async throws {
        try await $flashesSpy.withValue(Spy(returning: 0)) {
            try await test()
        }
    }
}

/// The examples of the "Move from 1.x to 2.0" guide, as the guide shows them.
@Suite("Guide: move from 1.x to 2.0")
struct MoveFromVersionOneGuide {
    @Test("The spy of an actor passes an inout function that isn't async on to its fake")
    func inoutFunctionOnAnActorReachesTheFake() async {
        let office = TicketOfficeSpy(forwardingTo: WorkingTicketOffice())
        // `var` because `take` changes it.
        var wanted = 3

        let sold = await office.take(&wanted)

        #expect(sold == 2)
        #expect(wanted == 1)
    }

    @Test("The old answer of an inout function on an actor can be scripted")
    func inoutFunctionOnAnActorTakesAScriptedAnswer() async {
        let office = TicketOfficeSpy(forwardingTo: WorkingTicketOffice())
        // `var` because `take` changes it.
        var wanted = 3
        office.takeSpy.willReturn(0)

        let sold = await office.take(&wanted)

        #expect(sold == 0)
        #expect(wanted == 3)
    }

    @Test("A bearer error code is made from any name")
    func bearerCodeIsMadeFromAnyName() {
        func refusal(named name: String) -> StubResponse {
            .unauthorized(BearerErrorCode(rawValue: name))
        }

        #expect(refusal(named: "insufficient_scope").status == 403)
        #expect(refusal(named: "insufficient_user_authentication").status == 401)
    }

    @Test("A double written by hand passes a set on to its fake")
    func doubleWrittenByHandPassesASetOn() {
        let radio = KitchenRadio(volume: 3)
        let double = SpyRadio(forwardingTo: radio)

        double.volume = 7

        #expect(radio.volume == 7)
        let expectedSets = [7]
        #expect(double.volumeSpy.sets == expectedSets)
    }

    @Test("A double written by hand gives a main actor test fresh static spies")
    @MainActor
    func doubleWrittenByHandGivesFreshStaticSpies() async throws {
        try await SpyLighthouse.withFreshSpies {
            SpyLighthouse.flashesSpy.willReturn(4)

            #expect(SpyLighthouse.flashesSpy() == 4)
        }

        #expect(SpyLighthouse.flashesSpy.callCount == 0)
    }
}

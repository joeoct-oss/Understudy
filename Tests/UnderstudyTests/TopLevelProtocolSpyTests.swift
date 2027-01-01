//
//  TopLevelProtocolSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// The spies of protocols at the top level of a file with a requirement off the protocol's global
/// actor, or one that names the `ID` of `Identifiable`. The macro leaves out the extension that
/// passes such a requirement on to a child's spy when it can't build, and only then.
@Suite("Spies of top-level protocols off their actor or that name their ID")
struct TopLevelProtocolSpyTests {
    @Test("A main-actor protocol's nonisolated function and subscript are called off the main actor")
    func topLevelMainActorProtocolWithANonisolatedFunctionHasASpy() async {
        let easel = await EaselSpy(subscript: "Sand", title: "Dunes")

        let title = easel.title()
        let row = easel[row: 2]

        let expectedRows = [2]
        #expect(title == "Dunes")
        #expect(row == "Sand")
        #expect(easel.titleSpy.callCount == 1)
        #expect(easel.subscriptSpy.calls == expectedRows)
    }

    @Test("A main-actor protocol's nonisolated static function is called off the main actor")
    func topLevelMainActorProtocolWithANonisolatedStaticFunctionHasASpy() async throws {
        try await AtelierSpy.withFreshSpies {
            AtelierSpy.townSpy.willReturn("Cairo")

            #expect(AtelierSpy.town() == "Cairo")
            #expect(AtelierSpy.townSpy.callCount == 1)
        }
    }

    @Test("A main-actor protocol's async requirements on another actor are called there")
    func asyncRequirementsOnAnotherActorHaveASpy() async throws {
        try await GallerySpy.withFreshSpies {
            GallerySpy.keysSpy.willReturn(2)
            let gallery = await GallerySpy(subscript: 9, crates: 3)

            let crates = await gallery.crates()
            let weight = await gallery[crate: 1]
            let keys = await GallerySpy.keys()

            #expect(crates == 3)
            #expect(weight == 9)
            #expect(keys == 2)
            #expect(gallery.cratesSpy.callCount == 1)
        }
    }

    @Test("A main-actor protocol's requirements on another actor that aren't async are called there")
    func synchronousRequirementsOnAnotherActorHaveASpy() async throws {
        try await ArchiveSpy.withFreshSpies {
            ArchiveSpy.keysSpy.willReturn(2)
            let archive = await ArchiveSpy(subscript: 9, crates: 3)

            let crates = await archive.crates()
            let weight = await archive[crate: 1]
            let keys = await ArchiveSpy.keys()

            let expectedCrates = [1]
            #expect(crates == 3)
            #expect(weight == 9)
            #expect(keys == 2)
            #expect(archive.cratesSpy.callCount == 1)
            #expect(archive.subscriptSpy.calls == expectedCrates)
        }
    }

    @Test("A child of a main-actor protocol passes on the async requirements off the main actor")
    func asyncRequirementsOffTheActorAreForwardedToTheSpy() async throws {
        try await PlanetariumSpy.withFreshSpies {
            PlanetariumSpy.townSpy.willReturn("Giza")
            let planetarium = await PlanetariumSpy(subscript: "Vega", title: "Orion", stars: 7)
            let show = await NightShowSpy(planetarium: planetarium)

            let title = await show.title()
            let star = await show[row: 2]
            let stars = await show.stars()
            let town = await NightShowSpy.town()

            #expect(title == "Orion")
            #expect(star == "Vega")
            #expect(stars == 7)
            #expect(town == "Giza")
            #expect(planetarium.titleSpy.callCount == 1)
        }
    }

    @Test("A requirement that names the protocol's own actor, with its module or without, is still passed on")
    @MainActor
    func requirementOnTheSameActorSpelledInFullIsForwardedToTheSpy() {
        let kiosk = KioskSpy(sell: 3, refund: 2)
        let night = NightKioskSpy(kiosk: kiosk)

        #expect(night.sell() == 3)
        #expect(night.refund() == 2)
        #expect(kiosk.sellSpy.callCount == 1)
        #expect(kiosk.refundSpy.callCount == 1)
    }

    @Test("An Identifiable protocol's function takes the ID of its spy")
    func topLevelIdentifiableProtocolThatNamesItsIDHasASpy() {
        let odometer = OdometerSpy(matches: true)

        let matches = odometer.matches(odometer.id)

        let expectedIDs = [odometer.id]
        #expect(matches)
        #expect(odometer.matchesSpy.calls == expectedIDs)
    }

    @Test("An Identifiable protocol's static function takes the ID of its spy")
    func topLevelIdentifiableProtocolWhoseStaticFunctionNamesItsIDHasASpy() async throws {
        try await TachometerSpy.withFreshSpies {
            let tachometer = TachometerSpy()
            TachometerSpy.ownsSpy.willReturn(true)

            #expect(TachometerSpy.owns(tachometer.id))
            #expect(TachometerSpy.ownsSpy.callCount == 1)
        }
    }

    @Test("An Identifiable protocol whose where clause fixes its ID is still a parent")
    func protocolThatFixesItsIDForwardsToItsSpy() {
        let id = UUID()
        let keycard = KeycardSpy(id: id, opens: true)
        let visitor = VisitorKeycardSpy(keycard: keycard)

        #expect(visitor.opens(id))
        #expect(keycard.opensSpy.callCount == 1)
    }
}

@globalActor
private actor StoreroomActor {
    static let shared = StoreroomActor()
}

// Shows a picture on the main actor, and says which one from anywhere.
@MainActor
@GenerateSpies
private protocol Easel {
    nonisolated subscript(row row: Int) -> String { get }

    nonisolated func title() -> String
    func show()
}

// Shows pictures on the main actor, in a town anyone may ask for.
@MainActor
@GenerateSpies
private protocol Atelier {
    nonisolated static func town() -> String
}

// Shows pictures on the main actor, and waits for what its storeroom says of the crates in it.
@MainActor
@GenerateSpies
private protocol Gallery {
    @StoreroomActor static func keys() async -> Int

    @StoreroomActor subscript(crate crate: Int) -> Int { get async }

    @StoreroomActor func crates() async -> Int
}

// Shows papers on the main actor, and counts the crates of its storeroom there.
@MainActor
@GenerateSpies
private protocol Archive {
    @StoreroomActor static func keys() -> Int

    @StoreroomActor subscript(crate crate: Int) -> Int { get }

    @StoreroomActor func crates() -> Int
}

// Shows the sky on the main actor, and answers questions about it from anywhere.
@MainActor
@GenerateSpies
private protocol Planetarium {
    nonisolated static func town() async -> String

    nonisolated subscript(row row: Int) -> String { get async }

    nonisolated func title() async -> String
    @StoreroomActor func stars() async -> Int
}

// A planetarium that opens at night.
@MainActor
@GenerateSpies
private protocol NightShow: Planetarium {
    func dim()
}

// Sells tickets on the main actor, written with its module, and takes them back on it, without.
@MainActor
@GenerateSpies
private protocol Kiosk {
    @_Concurrency.MainActor func sell() -> Int
    @MainActor func refund() -> Int
}

// A kiosk that closes in the morning.
@MainActor
@GenerateSpies
private protocol NightKiosk: Kiosk {
    func close()
}

// Tells whether an identity is its own.
@GenerateSpies
private protocol Odometer: Identifiable {
    func matches(_ other: ID) -> Bool
}

// Tells whether an identity is one of its kind.
@GenerateSpies
private protocol Tachometer: Identifiable {
    static func owns(_ other: ID) -> Bool
}

// Opens the doors its owner may use.
@GenerateSpies
private protocol Keycard: Identifiable where ID == UUID {
    var id: UUID { get }

    func opens(_ door: ID) -> Bool
}

// A keycard that is handed back at the end of the day.
@GenerateSpies
private protocol VisitorKeycard: Keycard {
    func handBack()
}

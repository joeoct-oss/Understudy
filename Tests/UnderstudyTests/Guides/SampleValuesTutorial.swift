//
//  SampleValuesTutorial.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySamples

// The tutorial's files, in the order a reader writes them: the app's files
// first, then its tests'.

/// Where a table is.
@Sample
public enum Seating {
    /// In the dining room.
    case indoors
    /// Outside, by the garden.
    case terrace
}

/// A table kept for someone.
@Sample
public struct Reservation {
    /// The reservation's own number.
    public let id: UUID
    /// Who the table is for.
    public let name: String
    /// How many guests come.
    @SampleDefault(2)
    public let guests: Int
    /// When they come.
    public let date: Date
    /// What the guest asked for.
    public let notes: String?
    /// Where they sit.
    public let seating: Seating
}

/// What the staff prepares for tonight.
public struct EveningPlan {
    private let reservations: [Reservation]

    /// The names on the door, in order.
    public var names: [String] {
        reservations.map(\.name)
    }

    /// Who needs the big table.
    public var largeParties: [String] {
        reservations
            .filter { reservation in reservation.guests >= 8 }
            .map(\.name)
    }

    /// The seats to set outside.
    public var terraceSeats: Int {
        reservations
            .filter { reservation in reservation.seating == .terrace }
            .reduce(0) { seats, reservation in seats + reservation.guests }
    }

    /// Makes the plan for these reservations.
    public init(reservations: [Reservation]) {
        self.reservations = reservations
    }
}

@Suite("The evening plan")
struct EveningPlanTests {
    @Test("A party of eight needs the big table")
    func findsLargeParties() {
        let reservations = [
            Reservation.sample(name: "Mona", guests: 8),
            Reservation.sample(name: "Omar", guests: 7),
        ]

        let plan = EveningPlan(reservations: reservations)

        let expectedNames = ["Mona"]
        #expect(plan.largeParties == expectedNames)
    }

    @Test("Only the terrace's guests sit outside")
    func countsTerraceSeats() {
        let reservations = [
            Reservation.sample(guests: 3, seating: .terrace),
            Reservation.sample(),
        ]

        let plan = EveningPlan(reservations: reservations)

        #expect(plan.terraceSeats == 3)
    }

    @Test("The door list keeps the order of the reservations")
    func keepsTheOrder() {
        let reservations = Reservation.samples(3)

        let plan = EveningPlan(reservations: reservations)

        let expectedNames = [
            "Reservation 1",
            "Reservation 2",
            "Reservation 3",
        ]
        #expect(plan.names == expectedNames)
    }
}

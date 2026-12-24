//
//  sample-values-09-evening-plan-tests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Restaurant
import Testing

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

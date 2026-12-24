//
//  sample-values-07-evening-plan-tests.swift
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
}

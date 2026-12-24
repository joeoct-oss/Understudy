//
//  sample-values-06-evening-plan.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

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

//
//  sample-values-02-reservation.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A table kept for someone.
public struct Reservation {
    /// The reservation's own number.
    public let id: UUID
    /// Who the table is for.
    public let name: String
    /// How many guests come.
    public let guests: Int
    /// When they come.
    public let date: Date
    /// What the guest asked for.
    public let notes: String?
}

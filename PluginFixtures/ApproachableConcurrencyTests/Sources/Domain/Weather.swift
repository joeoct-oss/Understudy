//
//  Weather.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Where forecasts come from.
public protocol WeatherService: Sendable {
    /// The unit temperatures are in.
    static func unit() -> String

    /// The temperature in `city`.
    func temperature(in city: String) async throws -> Int
}

// understudy:spy
/// A screen that lists cities.
@MainActor
public protocol CityList: Hashable {
    /// Adds `city` to the list.
    func add(_ city: String)
}

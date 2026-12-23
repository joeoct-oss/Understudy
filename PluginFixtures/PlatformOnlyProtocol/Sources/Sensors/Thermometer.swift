//
//  Thermometer.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Reads the temperature.
public protocol Thermometer: Sendable {
    /// The temperature, in degrees Celsius.
    func celsius() async -> Double
}

#if os(macOS)
    // understudy:spy
    /// Shows a reading in the menu bar.
    public protocol MenuBarReading: Sendable {
        /// Shows `celsius` in the menu bar.
        func show(_ celsius: Double)
    }
#endif

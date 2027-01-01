//
//  KeepBuildsAndTestsFastGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The example of the guide, as the guide shows it.
@Suite("Guide: keep builds and tests fast")
struct KeepBuildsAndTestsFastGuide {
    @Test("Polls once a second", .timeLimit(.minutes(1)))
    func pollsOnceASecond() async throws {
        let clock = TestClock()
        let station = WeatherStationSpy()
        let poller = Poller(station: station, clock: clock)

        async let polling: Void = poller.poll(times: 10)
        await clock.advance(by: .seconds(10))
        try await polling

        #expect(station.readingSpy.callCount == 10)
    }
}

/// What measures the weather.
@GenerateSpies
private protocol WeatherStation: Sendable {
    func reading() -> Int
}

/// Reads a weather station once a second.
private struct Poller: Sendable {
    /// The station it reads.
    let station: any WeatherStation
    /// The clock it sleeps on between two readings.
    let clock: any Clock<Duration>

    /// Waits a second and reads the station, `times` times.
    func poll(times: Int) async throws {
        for _ in 0..<times {
            try await clock.sleep(for: .seconds(1))
            _ = station.reading()
        }
    }
}

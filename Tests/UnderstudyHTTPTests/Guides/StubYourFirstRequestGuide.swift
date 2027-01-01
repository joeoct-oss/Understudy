//
//  StubYourFirstRequestGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP
import XCTest

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The weather the guide's API sends.
///
/// Conformances:
/// - `Codable`, so the API sends it as JSON and a route answers with it.
/// - `Equatable`, so a test compares what the client decoded.
private struct Forecast: Codable, Equatable {
    let city: String
    let degrees: Int
}

/// Why the guide's client has no forecast.
///
/// Conformances:
/// - `Error`, so the client throws it.
private enum WeatherError: Error {
    case serviceUnavailable
}

/// The guide's network layer: it takes the session it sends its requests through.
private struct WeatherClient {
    let session: URLSession

    func forecast(for city: String) async throws -> Forecast {
        guard
            let address = URL(
                string: "https://api.example.com/forecast"
            )
        else {
            throw URLError(.badURL)
        }
        let query = [URLQueryItem(name: "city", value: city)]
        let forecastAddress = address.appending(
            queryItems: query
        )
        let (body, response) = try await session.data(
            from: forecastAddress
        )
        let status = (response as? HTTPURLResponse)?.statusCode
        guard status == 200 else {
            throw WeatherError.serviceUnavailable
        }
        return try JSONDecoder().decode(
            Forecast.self,
            from: body
        )
    }
}

/// The examples of the "Stub your first request" guide, as the guide shows them.
@Suite("Guide: stub your first request")
struct StubYourFirstRequestGuide {
    @Test("The client decodes the forecast the server sends")
    func decodesTheForecast() async throws {
        let server = StubServer()
        let sunny = Forecast(city: "Cairo", degrees: 31)
        server.route(.get, "/forecast")
            .willReturn(try .json(sunny))
        let client = WeatherClient(session: server.session())

        let forecast = try await client.forecast(for: "Cairo")

        #expect(forecast == sunny)
    }

    @Test("A server error reaches the caller as the client's own error")
    func mapsAServerError() async {
        let server = StubServer()
        server.route(.get, "/forecast")
            .willReturn(.status(503))
        let client = WeatherClient(session: server.session())

        await #expect(throws: WeatherError.serviceUnavailable) {
            try await client.forecast(for: "Cairo")
        }
    }

    @Test("Being offline reaches the caller as the session's error")
    func passesOnBeingOffline() async {
        let server = StubServer()
        server.route(.get, "/forecast")
            .willThrow(URLError(.notConnectedToInternet))
        let client = WeatherClient(session: server.session())

        await #expect(throws: URLError.self) {
            try await client.forecast(for: "Cairo")
        }
    }

    @Test("The client asks for the city it was given")
    func asksForTheCity() async throws {
        let server = StubServer()
        let forecastRoute = server.route(.get, "/forecast")
        forecastRoute.willReturn(
            try .json(Forecast(city: "Cairo", degrees: 31))
        )
        let client = WeatherClient(session: server.session())

        _ = try await client.forecast(for: "Cairo")

        #expect(forecastRoute.callCount == 1)
        let request = try #require(forecastRoute.lastCall)
        #expect(request.url.query == "city=Cairo")
    }
}

/// The guide's XCTest example, as the guide shows it. It is an XCTest test, since that is what the
/// example is about.
final class ForecastTests: XCTestCase {
    func testShowsTheForecast() async throws {
        let server = StubServer()
        addTeardownBlock { server.verify() }
        let sunny = Forecast(city: "Cairo", degrees: 31)
        server.route(.get, "/forecast")
            .willReturn(try .json(sunny))
        let client = WeatherClient(session: server.session())

        let forecast = try await client.forecast(for: "Cairo")

        XCTAssertEqual(forecast, sunny)
    }
}

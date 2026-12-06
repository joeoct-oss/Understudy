//
//  DecodeAndServeRecordedJSONGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// A profile as the guide's server sends it.
///
/// Conformances:
/// - `Decodable`, so the guide's fixture decodes into it.
private struct Profile: Decodable {
    let name: String
}

/// A subscriber as the guide's server sends it, in snake case with an ISO 8601 date.
///
/// Conformances:
/// - `Decodable`, so the guide's fixture decodes into it.
private struct Subscriber: Decodable {
    let userName: String
    let joinedAt: Date
    let address: Address
}

/// Where the guide's subscriber lives.
///
/// Conformances:
/// - `Decodable`, so it decodes as part of the subscriber.
private struct Address: Decodable {
    let city: String
}

/// The examples of the "Decode and serve recorded JSON" guide, as the guide shows them. The
/// serving example needs `UnderstudyHTTP`; `FixtureResponseTests` serves a fixture the same way.
@Suite("Guide: decode and serve recorded JSON")
struct DecodeAndServeRecordedJSONGuide {
    @Test("A fixture decodes into the type the test names")
    func decodesTheProfile() throws {
        let profile = try Fixture.decode(
            Profile.self,
            named: "profile",
            in: .module
        )

        #expect(profile.name == "Ana")
    }

    @Test("A fixture decodes with the decoder the app uses")
    func decodesWithTheAppsDecoder() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601

        let subscriber = try Fixture.decode(
            Subscriber.self,
            named: "subscriber",
            in: .module,
            decoder: decoder
        )

        #expect(subscriber.address.city == "Cairo")
    }
}

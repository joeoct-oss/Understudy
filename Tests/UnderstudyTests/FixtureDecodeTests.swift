//
//  FixtureDecodeTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// A subscriber as the server sends it.
///
/// Conformances:
/// - `Decodable`, so the fixture decodes into it.
/// - `Equatable`, so a test compares the decoded subscriber with the one it expects.
private struct Subscriber: Decodable, Equatable {
    let userName: String
    let joinedAt: Date
    let address: SubscriberAddress
}

/// Where a subscriber lives.
///
/// Conformances:
/// - `Decodable`, so it decodes as part of the subscriber.
/// - `Equatable`, so the subscriber it is part of compares.
private struct SubscriberAddress: Decodable, Equatable {
    let city: String
    let streetName: String
}

/// A file that holds a user, which holds an address, which must hold a city.
///
/// Conformances:
/// - `Decodable`, so the broken files are decoded into it.
private struct Envelope: Decodable {
    let user: EnvelopeUser
}

/// The user in an envelope.
///
/// Conformances:
/// - `Decodable`, so it decodes as part of the envelope.
private struct EnvelopeUser: Decodable {
    let address: EnvelopeAddress
}

/// The address of an envelope's user.
///
/// Conformances:
/// - `Decodable`, so it decodes as part of the user.
private struct EnvelopeAddress: Decodable {
    let city: String
}

/// An order whose items each have a whole number quantity.
///
/// Conformances:
/// - `Decodable`, so the broken order file is decoded into it.
private struct Order: Decodable {
    let items: [OrderItem]
}

/// One line of an order.
///
/// Conformances:
/// - `Decodable`, so it decodes as part of the order.
private struct OrderItem: Decodable {
    let quantity: Int
}

/// An error that isn't a decoder's, for the error a test helper of its own passes in.
///
/// Conformances:
/// - `Error`, so it can be the underlying error.
private struct ReadFailure: Error { }

/// A test decodes a JSON file its target ships in one line, with its own decoder, and a file that
/// doesn't decode names the file and the key where decoding stopped.
///
/// The files are in `JSONFixtures`: `Subscribers/subscriber.json`, a whole subscriber in snake
/// case with an ISO 8601 date, and in `Broken/`, files that each miss the shape in one way.
@Suite("Fixture files decode, or say where they don't")
struct FixtureDecodeTests {
    /// The decoder an app that reads snake case keys and ISO 8601 dates would use.
    let snakeCaseDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    @Test("A fixture decodes into a nested value with the decoder the test gives")
    func decodeGivesTheValue() throws {
        let subscriber = try Fixture.decode(
            Subscriber.self,
            named: "subscriber",
            in: .module,
            decoder: snakeCaseDecoder
        )

        let joinedAt = Date(timeIntervalSince1970: 1_796_119_200)
        let address = SubscriberAddress(city: "Cairo", streetName: "Tahrir")
        #expect(subscriber == Subscriber(userName: "Ana", joinedAt: joinedAt, address: address))
    }

    @Test("A file missing a key throws FixtureDecodingFailed with the file, the key path and the line")
    func badFixtureThrowsAtTheKey() {
        let decodeSite = #_sourceLocation

        let failure = caughtError(FixtureDecodingFailed.self) {
            try Fixture.decode(Envelope.self, named: "user-without-city", in: .module, sourceLocation: decodeSite)
        }

        #expect(failure != nil)
        #expect(failure?.file == "JSONFixtures/Broken/user-without-city.json")
        #expect(failure?.typeName == "Envelope")
        #expect(failure?.keyPath == "user.address.city")
        #expect(failure?.sourceLocation == decodeSite)
        let expected =
            "JSONFixtures/Broken/user-without-city.json didn't decode as Envelope at user.address.city:"
            + " no value for the key \"city\""
        #expect(failure?.description == expected)
    }

    @Test("A null where a value must be names the key path of the null")
    func nullValueThrowsAtTheKey() {
        let failure = caughtError(FixtureDecodingFailed.self) {
            try Fixture.decode(Envelope.self, named: "user-with-null-city", in: .module)
        }

        #expect(failure != nil)
        #expect(failure?.keyPath == "user.address.city")
        let prefix = "JSONFixtures/Broken/user-with-null-city.json didn't decode as Envelope at user.address.city: "
        #expect(failure?.description.hasPrefix(prefix) == true)
    }

    @Test("A value of the wrong type in an array names the item's place in the key path")
    func wrongTypeInAnArrayThrowsAtItsPlace() {
        let failure = caughtError(FixtureDecodingFailed.self) {
            try Fixture.decode(Order.self, named: "order-with-text-quantity", in: .module)
        }

        #expect(failure != nil)
        #expect(failure?.keyPath == "items[1].quantity")
    }

    @Test("A file that isn't JSON throws FixtureDecodingFailed with the file and no key path")
    func fileThatIsNotJSONThrowsWithNoKeyPath() {
        let failure = caughtError(FixtureDecodingFailed.self) {
            try Fixture.decode(Envelope.self, named: "not-json", in: .module)
        }

        #expect(failure != nil)
        #expect(failure?.keyPath == "")
        let prefix = "JSONFixtures/Broken/not-json.json didn't decode as Envelope: "
        #expect(failure?.description.hasPrefix(prefix) == true)
    }

    @Test("A wrong name throws FixtureNotFound, as reading the file does")
    func missingFixtureThrowsNotFound() {
        #expect(throws: FixtureNotFound.self) {
            try Fixture.decode(Envelope.self, named: "envelope", in: .module)
        }
    }

    @Test("An error that isn't the decoder's gives no key path and is described as it is")
    func otherErrorHasNoKeyPath() {
        let failure = FixtureDecodingFailed(file: "profile.json", typeName: "Profile", underlyingError: ReadFailure())

        #expect(failure.keyPath == "")
        #expect(failure.description == "profile.json didn't decode as Profile: ReadFailure()")
    }
}

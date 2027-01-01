//
//  XCTestUseTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP
import XCTest

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Where a screen reads its profile from.
///
/// Requirements:
/// - `Sendable`, because a test loads the profile in a task of its own.
@GenerateSpies
private protocol ProfileStore: Sendable {
    static func version() -> Int

    func profile(named name: String) async -> Profile
}

/// A profile, as a store keeps it and a server sends it.
///
/// Conformances:
/// - `Codable`, so it is read from a fixture file and a server's answer.
/// - `Equatable`, so a test compares it with the one it expects.
/// - `Sendable`, so an async call can give it back.
private struct Profile: Codable, Equatable, Sendable {
    let name: String
    let city: String
}

/// Each part of Understudy, used in an XCTest test with nothing wrong, which must pass. The tests
/// that must fail are in XCTestReports/.
final class XCTestUseTests: XCTestCase {
    /// The profile the store, the fixture and the server give.
    private static let ana = Profile(name: "Ana", city: "Cairo")

    func testASpyAnswersRecordsAndVerifies() async {
        let store = ProfileStoreSpy(profile: Self.ana)
        store.profileSpy.expect("ana")

        let profile = await store.profile(named: "ana")

        XCTAssertEqual(profile, Self.ana)
        XCTAssertEqual(store.profileSpy.lastCall, "ana")
        XCTAssertEqual(store.profileSpy.verify(), [])
    }

    func testAHeldCallWaitsForTheTest() async {
        let store = ProfileStoreSpy(profile: Profile(name: "", city: ""))
        let load = store.profileSpy.holdNextCall()
        let task = Task { await store.profile(named: "ana") }

        await load.arrived()
        load.resume(returning: Self.ana)

        let profile = await task.value
        XCTAssertEqual(profile, Self.ana)
    }

    func testFreshStaticSpiesStartWithNoCalls() async throws {
        try await ProfileStoreSpy.withFreshSpies {
            ProfileStoreSpy.versionSpy.willReturn(2)
            XCTAssertEqual(ProfileStoreSpy.version(), 2)
        }
        try await ProfileStoreSpy.withFreshSpies {
            XCTAssertEqual(ProfileStoreSpy.versionSpy.callCount, 0)
        }
    }

    func testTheClockMovesOnlyWhenTheTestMovesIt() async throws {
        let clock = TestClock()
        let start = clock.now

        async let wake: Void = clock.sleep(for: .seconds(60))
        await clock.advance(by: .seconds(60))

        try await wake
        XCTAssertEqual(start.duration(to: clock.now), .seconds(60))
    }

    func testAFixtureIsReadFromTheTestBundle() throws {
        let profile = try Fixture.decode(Profile.self, named: "profile", in: .module)

        XCTAssertEqual(profile, Self.ana)
    }

    func testAStubServerAnswersTheSession() async throws {
        let server = StubServer()
        let profileRoute = server.route(.get, "/me")
        profileRoute.willReturn(try .json(Self.ana))
        let address = try XCTUnwrap(URL(string: "https://example.com/me"))

        let (body, _) = try await server.session().data(from: address)

        XCTAssertEqual(try JSONDecoder().decode(Profile.self, from: body), Self.ana)
        XCTAssertEqual(profileRoute.callCount, 1)
        XCTAssertEqual(server.verify(), [])
    }
}

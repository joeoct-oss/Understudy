//
//  TestRetriesAndTimeoutsGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A person, as the guide's API sends one.
///
/// Conformances:
/// - `Codable`, so the API sends it as JSON and a route answers with it.
/// - `Sendable`, so it crosses from the session to the test.
private struct User: Codable, Sendable {
    let name: String
}

/// The guide's client: it fetches the signed-in user, and tries again twice after a timeout,
/// waiting longer each time.
///
/// Conformances:
/// - `Sendable`, so a test calls it from any task: it holds only constants that are `Sendable`.
private final class ProfileClient: Sendable {
    private let session: URLSession
    private let profileURL: URL
    private let clock: any Clock<Duration>
    private let timeout: TimeInterval
    private let attempts: Int

    init(
        session: URLSession,
        profileURL: URL,
        clock: any Clock<Duration> = ContinuousClock(),
        timeout: TimeInterval = 30
    ) {
        attempts = 3
        self.session = session
        self.profileURL = profileURL
        self.clock = clock
        self.timeout = timeout
    }

    func currentUser() async throws -> User {
        for attempt in 1..<attempts {
            do {
                return try await fetchUser()
            } catch let error as URLError where error.code == .timedOut {
                try await clock.sleep(for: .seconds(2 * attempt))
            }
        }
        return try await fetchUser()
    }

    private func fetchUser() async throws -> User {
        // `var` because the timeout is set after it is made.
        var request = URLRequest(url: profileURL)
        request.timeoutInterval = timeout
        let (body, _) = try await session.data(for: request)
        return try JSONDecoder().decode(User.self, from: body)
    }
}

/// The examples of the "Test retries and timeouts" guide, as the guide shows them.
@Suite("Guide: test retries and timeouts")
struct TestRetriesAndTimeoutsGuide {
    @Test("Retries after a timeout, once the backoff passes", .timeLimit(.minutes(1)))
    func retriesAfterATimeout() async throws {
        let clock = TestClock()
        let server = StubServer(clock: clock)
        let profileRoute = server.route(.get, "/me")
        let slowProfile = try StubResponse.json(User(name: "Ana")).delayed(by: .seconds(45))
        let profile = try StubResponse.json(User(name: "Ana"))
        profileRoute.willGiveNext(.success(slowProfile), then: .success(profile))
        let profileClient = ProfileClient(
            session: server.session(),
            profileURL: try #require(URL(string: "https://api.example.com/me")),
            clock: clock,
            timeout: 30
        )

        async let user = profileClient.currentUser()
        try #require(await profileRoute.nextCall(within: 10) != nil)
        await clock.advance(by: .seconds(30))
        try #require(await clock.waitForSleep(endingWithin: .seconds(2), within: 10))
        await clock.advance(by: .seconds(2))

        #expect(try await user.name == "Ana")
        #expect(profileRoute.callCount == 2)
    }

    @Test("Gives up with the timeout after the last try", .timeLimit(.minutes(1)))
    func givesUpAfterTheLastTry() async throws {
        let clock = TestClock()
        let server = StubServer(clock: clock)
        let profileRoute = server.route(.get, "/me")
        profileRoute.willReturn(try StubResponse.json(User(name: "Ana")).delayed(by: .seconds(45)))
        let profileClient = ProfileClient(
            session: server.session(),
            profileURL: try #require(URL(string: "https://api.example.com/me")),
            clock: clock,
            timeout: 30
        )

        async let user = profileClient.currentUser()
        try #require(await profileRoute.nextCall(within: 10) != nil)
        await clock.advance(by: .seconds(30))
        try #require(await clock.waitForSleep(endingWithin: .seconds(2), within: 10))
        await clock.advance(by: .seconds(2))
        try #require(await profileRoute.nextCall(within: 10) != nil)
        // Ends the advance that woke the client, so its next backoff counts from the timeout.
        await clock.advance()
        await clock.advance(by: .seconds(30))
        try #require(await clock.waitForSleep(endingWithin: .seconds(4), within: 10))
        await clock.advance(by: .seconds(4))
        try #require(await profileRoute.nextCall(within: 10) != nil)
        await clock.advance(by: .seconds(30))

        // `var` because the catch sets it when the last try fails.
        var failure: URLError?
        do {
            _ = try await user
        } catch {
            failure = error as? URLError
        }
        #expect(failure?.code == .timedOut)
        #expect(profileRoute.callCount == 3)
    }
}

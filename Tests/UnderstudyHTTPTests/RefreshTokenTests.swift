//
//  RefreshTokenTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP

// `.verifiesMocks` needs Swift 6.1, as the trait does.
#if compiler(>=6.1)

    /// A whole network layer under test: requests that race one refresh, a failed refresh, a retry
    /// limit and a server error, each checked through the routes and a spy of the app's token
    /// store.
    @Suite("Testing a refresh-token flow end to end")
    struct RefreshTokenTests {
        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("Three requests that get a 401 share one refresh, then retry with the new token", .verifiesMocks)
        func refreshTokenRace() async throws {
            let server = StubServer()
            let tokenStore = TokenStoreSpy()
            let apiClient = APIClient(session: server.session(), tokenStore: tokenStore)

            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.unauthorized(.invalidToken), when: { request in request.bearerToken == "old" })
            profileRoute.willReturn(.json(User(name: "Ana")), when: { request in request.bearerToken == "new" })
            let tokenRoute = server.route(.post, "/oauth/token")
            let heldRefresh = tokenRoute.holdNextCall()

            async let firstProfile = apiClient.currentUser()
            async let secondProfile = apiClient.currentUser()
            async let thirdProfile = apiClient.currentUser()

            let refreshRequest = await heldRefresh.arrived()
            for _ in 1...3 {
                _ = await profileRoute.nextCall(within: 5)
            }
            heldRefresh.resume(returning: .oauthToken(access: "new", refresh: "second", expiresIn: 3_600))
            let users = try await [firstProfile, secondProfile, thirdProfile]

            #expect(refreshRequest?.oauthTokenRequest?.grant == .refreshToken("first"))
            #expect(users == Array(repeating: User(name: "Ana"), count: 3))
            tokenRoute.expect(times: 1)
            profileRoute.expect(times: 3, where: { request in request.bearerToken == "old" })
            profileRoute.expect(times: 3, where: { request in request.bearerToken == "new" })
            tokenStore.saveSpy.expect(Tokens(access: "new", refresh: "second"))
        }

        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A 401 for the new token while it is being saved starts a refresh of its own, saved after the first")
        func refusedNewTokenDuringSaveRefreshesAgain() async throws {
            let server = StubServer()
            let tokenStore = TokenStoreSpy()
            let apiClient = APIClient(session: server.session(), tokenStore: tokenStore)
            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.unauthorized(.invalidToken), when: { request in request.bearerToken != "newest" })
            profileRoute.willReturn(.json(User(name: "Ana")), when: { request in request.bearerToken == "newest" })
            let tokenRoute = server.route(.post, "/oauth/token")
            tokenRoute.willGiveNext(
                .success(.oauthToken(access: "new", refresh: "second", expiresIn: 3_600)),
                then: .success(.oauthToken(access: "newest", refresh: "third", expiresIn: 3_600))
            )
            let heldSave = tokenStore.saveSpy.holdNextCall()

            async let firstProfile = outcome { try await apiClient.currentUser() }
            _ = await heldSave.arrived(within: 5)
            _ = await tokenStore.saveSpy.nextCall(within: 5)
            async let secondProfile = outcome { try await apiClient.currentUser() }
            for _ in 1...2 {
                _ = await tokenRoute.nextCall(within: 5)
            }
            let saveWhileHeld = await tokenStore.saveSpy.nextCall(within: 0.5)
            heldSave.resume(returning: ())
            let failures = await [firstProfile, secondProfile]

            let noFailures: [APIError?] = [nil, nil]
            #expect(failures == noFailures)
            #expect(saveWhileHeld == nil)
            #expect(tokenRoute.calls.last?.oauthTokenRequest?.grant == .refreshToken("second"))
            let savedInOrder = [Tokens(access: "new", refresh: "second"), Tokens(access: "newest", refresh: "third")]
            #expect(tokenStore.saveSpy.calls == savedInOrder)
        }

        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A refresh the server refuses fails every request that waited on it, and clears the tokens")
        func failedRefreshFailsEveryWaitingRequest() async throws {
            let server = StubServer()
            let tokenStore = TokenStoreSpy()
            let apiClient = APIClient(session: server.session(), tokenStore: tokenStore)
            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.unauthorized(.invalidToken))
            let tokenRoute = server.route(.post, "/oauth/token")
            let heldRefresh = tokenRoute.holdNextCall()

            async let firstProfile = outcome { try await apiClient.currentUser() }
            async let secondProfile = outcome { try await apiClient.currentUser() }

            _ = await heldRefresh.arrived()
            for _ in 1...2 {
                _ = await profileRoute.nextCall(within: 5)
            }
            heldRefresh.resume(returning: .oauthError(.invalidGrant))
            let failures = await [firstProfile, secondProfile]

            let signedOut: [APIError?] = [.signedOut, .signedOut]
            #expect(failures == signedOut)
            #expect(tokenRoute.callCount == 1)
            #expect(tokenStore.clearSpy.callCount == 1)
            #expect(!tokenStore.saveSpy.wasCalled)
        }

        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A refresh whose answer doesn't decode signs out every request that waited on it")
        func undecodableRefreshSignsOutEveryWaitingRequest() async throws {
            let server = StubServer()
            let apiClient = APIClient(session: server.session(), tokenStore: TokenStoreSpy())
            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.unauthorized(.invalidToken))
            let heldRefresh = server.route(.post, "/oauth/token").holdNextCall()

            async let firstProfile = outcome { try await apiClient.currentUser() }
            async let secondProfile = outcome { try await apiClient.currentUser() }

            _ = await heldRefresh.arrived()
            for _ in 1...2 {
                _ = await profileRoute.nextCall(within: 5)
            }
            heldRefresh.resume(returning: .status(200))
            let failures = await [firstProfile, secondProfile]

            let signedOut: [APIError?] = [.signedOut, .signedOut]
            #expect(failures == signedOut)
        }

        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A refresh token with form characters reaches the token endpoint whole")
        func refreshTokenWithFormCharactersArrivesWhole() async throws {
            let server = StubServer()
            let formToken = "r+1&scope=admin%2F="
            let apiClient = APIClient(
                session: server.session(),
                tokens: Tokens(access: "old", refresh: formToken),
                tokenStore: TokenStoreSpy()
            )
            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.unauthorized(.invalidToken), when: { request in request.bearerToken == "old" })
            profileRoute.willReturn(.json(User(name: "Ana")), when: { request in request.bearerToken == "new" })
            let tokenRoute = server.route(.post, "/oauth/token")
            tokenRoute.willReturn(.oauthToken(access: "new"))

            _ = try await apiClient.currentUser()

            let sent = try #require(tokenRoute.calls.first?.oauthTokenRequest)
            #expect(sent == OAuthTokenRequest(grant: .refreshToken(formToken)))
        }

        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A retry that gets a 401 again stops, after two requests")
        func retryThatGets401AgainStops() async throws {
            let server = StubServer()
            let apiClient = APIClient(session: server.session(), tokenStore: TokenStoreSpy())
            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.status(401))
            server.route(.post, "/oauth/token").willReturn(.oauthToken(access: "new"))

            let failure = await outcome { try await apiClient.currentUser() }

            #expect(failure == .signedOut)
            profileRoute.expect(times: 2)
            #expect(profileRoute.verify().isEmpty)
        }

        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A server error reaches the client as its own error")
        func mapsAServerErrorToAppError() async {
            let server = StubServer()
            server.route(.get, "/me").willReturn(.status(503))
            let apiClient = APIClient(session: server.session(), tokenStore: TokenStoreSpy())

            await #expect(throws: APIError.serviceUnavailable) {
                try await apiClient.currentUser()
            }
            server.route(.get, "/me").willReturn(.status(418))
            await #expect(throws: APIError.unexpectedStatus(418)) {
                try await apiClient.currentUser()
            }
        }

        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A route's met expectation passes under .verifiesMocks", .verifiesMocks)
        func verifiesMocksPassesAMetRoute() async throws {
            let server = StubServer()
            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.status(200))

            let tokenHeader = ["Authorization": "Bearer token"]
            _ = try await fetch("https://api.example.com/me", through: server.session(), headers: tokenHeader)

            profileRoute.expect(times: 1, where: { request in request.bearerToken == "token" })
        }

        // A problem the trait finds is recorded after the test's body, where no `withKnownIssue`
        // in the body sees it, so this runs its body through the trait's own scope, as Swift
        // Testing does, and reads what was recorded.
        @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
        @Test("A route's unmet expectation is reported by .verifiesMocks when the test ends")
        func verifiesMocksReportsAnUnmetRoute() async throws {
            let test = try #require(Test.current)
            let recorded = Spy<Issue, Bool>(returning: true)

            try await withKnownIssue(isIntermittent: true) {
                try await VerifiesMocks.verifiesMocks.provideScope(for: test, testCase: Test.Case.current) {
                    let server = StubServer()
                    server.route(.get, "/me").expect(times: 1)
                }
            } matching: { issue in
                recorded(issue)
            }

            let messages = recorded.calls.map { issue in issue.comments.map(\.rawValue).joined() }
            let unmet = ["expected 1 call with a matching input, got 0 calls"]
            #expect(messages == unmet)
        }

        // The `APIError` `body` fails with, or `nil` when it succeeds. Any other error fails the
        // test here, so it never reads as a success.
        private func outcome(_ body: () async throws -> User) async -> APIError? {
            do {
                _ = try await body()
                return nil
            } catch let apiError as APIError {
                return apiError
            } catch {
                Issue.record(error, "Expected an APIError or a success")
                return nil
            }
        }
    }
#endif

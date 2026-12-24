//
//  APIClient.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Understudy

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A person, as the API sends one.
///
/// Conformances:
/// - `Codable`, so the API sends it as JSON and a route answers with it.
/// - `Equatable`, so a test compares what the client decoded.
/// - `Sendable`, so it crosses from the session to the test.
struct User: Codable, Equatable, Sendable {
    /// The person's name.
    let name: String
}

/// The app's tokens, as the app keeps them.
///
/// Conformances:
/// - `Equatable`, so a test checks what was saved.
/// - `Sendable`, so the token store's spy can keep them.
struct Tokens: Equatable, Sendable {
    /// The access token the API takes.
    let access: String
    /// The refresh token the token endpoint takes.
    let refresh: String
}

/// Where the app keeps its tokens between launches; the tests spy on it.
///
/// Conformances:
/// - `Sendable`, so the client actor can hold one.
@GenerateSpies
protocol TokenStore: Sendable {
    /// Keeps new tokens.
    func save(_ tokens: Tokens) async
    /// Forgets the tokens, once a refresh fails.
    func clear() async
}

/// Why a call to the API failed.
///
/// Conformances:
/// - `Error`, so the client throws it.
/// - `Equatable`, so a test checks which one came out.
enum APIError: Error, Equatable {
    /// The API answered 503.
    case serviceUnavailable
    /// The tokens were refused, even after a refresh, or the refresh failed.
    case signedOut
    /// Any other status.
    case unexpectedStatus(Int)
}

/// An app's network layer, as the tests drive it: it sends the access token, and on a 401 it
/// refreshes once, sharing one refresh between every request that got a 401 meanwhile, then
/// tries again once.
actor APIClient {
    /// Where the API lives.
    private static let baseURL = URL(string: "https://api.example.com") ?? URL(fileURLWithPath: "/")

    /// The characters a form value keeps as they are: letters, digits and `-._~`. Every other
    /// character, such as `+`, `&`, `=` or `%`, is percent-encoded, so the value reads back whole.
    private static let formValueCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

    /// The session every request goes through: the test's.
    private let session: URLSession

    /// Where new tokens are saved.
    private let tokenStore: any TokenStore

    /// The tokens the client sends now. `var` because a refresh replaces them.
    private var tokens: Tokens

    /// How many times new tokens went in, so a request knows whether the tokens it sent are
    /// still current even when a later refresh hands back the same pair. `var` because each
    /// refresh counts up.
    private var tokensVersion: Int

    /// The refresh in flight and the version of the tokens it replaces. Only a request that sent
    /// that version waits for it. `var` because a refresh starts and ends.
    private var refreshing: (replacing: Int, task: Task<Tokens, any Error>)?

    /// The last write to the token store, which the next write waits for, so writes finish in
    /// the order they were made. `var` because each write replaces it.
    private var lastStoreWrite: Task<Void, Never>?

    /// Whether a refresh failed, so a request whose 401 comes after it signs out too, instead
    /// of starting another refresh. `var` because a failed refresh sets it.
    private var isSignedOut: Bool

    /// Creates a client that sends `tokens` through `session`.
    init(session: URLSession, tokens: Tokens = Tokens(access: "old", refresh: "first"), tokenStore: any TokenStore) {
        tokensVersion = 0
        isSignedOut = false
        self.session = session
        self.tokens = tokens
        self.tokenStore = tokenStore
    }

    /// The error a failed status gives.
    private static func error(for status: Int) -> APIError {
        let errors = [401: APIError.signedOut, 503: .serviceUnavailable]
        return errors[status] ?? .unexpectedStatus(status)
    }

    /// The signed-in person, refreshing the tokens once on a 401.
    func currentUser() async throws -> User {
        // `var` because the first 401 uses up the one refresh.
        var refreshed = false
        while true {
            let sentVersion = tokensVersion
            let (body, status) = try await send(path: "/me", token: tokens.access)
            if status == 200 {
                return try JSONDecoder().decode(User.self, from: body)
            }
            guard status == 401, !refreshed else {
                throw Self.error(for: status)
            }
            refreshed = true
            try await refresh(replacing: sentVersion)
        }
    }

    /// Refreshes the tokens, unless another request already did since `staleVersion` was sent,
    /// or joins the refresh in flight. A failed refresh clears the tokens and signs out.
    private func refresh(replacing staleVersion: Int) async throws {
        guard !isSignedOut else {
            throw APIError.signedOut
        }
        guard tokensVersion == staleVersion else {
            return
        }
        if let refreshing, refreshing.replacing == staleVersion {
            let joined: Tokens
            do {
                joined = try await refreshing.task.value
            } catch {
                throw APIError.signedOut
            }
            install(joined, replacing: staleVersion, from: refreshing.task)
            return
        }
        let refreshToken = tokens.refresh
        let refresh = Task {
            try await requestTokens(refreshToken: refreshToken)
        }
        refreshing = (replacing: staleVersion, task: refresh)
        let refreshed: Tokens
        do {
            refreshed = try await refresh.value
        } catch {
            if refreshing?.task == refresh {
                refreshing = nil
            }
            isSignedOut = true
            await writeToStore { tokenStore in await tokenStore.clear() }
            throw APIError.signedOut
        }
        install(refreshed, replacing: staleVersion, from: refresh)
        // A newer refresh may have finished first, and its tokens are the ones to keep. A later
        // refresh that failed has cleared the store, which stays cleared.
        if !isSignedOut, tokensVersion == staleVersion + 1 {
            await writeToStore { tokenStore in await tokenStore.save(refreshed) }
        }
    }

    /// Puts `refreshed` in place of the tokens at `staleVersion` and ends `finished`, the refresh
    /// that gave it, with no suspension between, whichever waiting request resumes first. Tokens
    /// a later refresh put in, even the same pair, and any other refresh stay.
    private func install(_ refreshed: Tokens, replacing staleVersion: Int, from finished: Task<Tokens, any Error>) {
        if tokensVersion == staleVersion {
            tokens = refreshed
            tokensVersion += 1
        }
        if refreshing?.task == finished {
            refreshing = nil
        }
    }

    /// Runs `write` on the token store once every earlier write has finished. The order is set
    /// before any suspension, so a slow older write never lands after a newer one.
    private func writeToStore(_ write: @escaping @Sendable (any TokenStore) async -> Void) async {
        let earlierWrite = lastStoreWrite
        let store = tokenStore
        let thisWrite = Task {
            await earlierWrite?.value
            await write(store)
        }
        lastStoreWrite = thisWrite
        await thisWrite.value
    }

    /// New tokens from the token endpoint for `refreshToken`.
    private func requestTokens(refreshToken: String) async throws -> Tokens {
        // `var` because the method, headers and body are set after it is made.
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("oauth/token"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let formValue = refreshToken.addingPercentEncoding(withAllowedCharacters: Self.formValueCharacters) ?? ""
        request.httpBody = Data("grant_type=refresh_token&refresh_token=\(formValue)".utf8)
        let (body, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw APIError.signedOut
        }
        let token = try JSONDecoder().decode(TokenAnswer.self, from: body)
        return Tokens(access: token.accessToken, refresh: token.refreshToken ?? refreshToken)
    }

    /// The body and status of a GET of `path` with `token`.
    private func send(path: String, token: String) async throws -> (Data, Int) {
        // `var` because the token is set after it is made.
        var request = URLRequest(url: Self.baseURL.appendingPathComponent(path))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (body, response) = try await session.data(for: request)
        return (body, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// The token endpoint's answer, as the client reads it.
///
/// Conformances:
/// - `Decodable`, so the client reads it from JSON.
private struct TokenAnswer: Decodable {
    /// The standard's field names.
    ///
    /// Conformances:
    /// - `String` raw values and `CodingKey`, so each property is read from the standard's
    ///   field name.
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
    }

    /// The new access token.
    let accessToken: String
    /// A new refresh token, when the server rotates it.
    let refreshToken: String?
}

//
//  AuthResponses.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing

/// An OAuth 2 token endpoint's error code (RFC 6749 §5.2).
///
/// Conformances:
/// - `Sendable`, so a response that names it can cross tasks.
public enum OAuthErrorCode: String, Sendable {
    /// `invalid_request`: a parameter is missing or wrong.
    case invalidRequest = "invalid_request"
    /// `invalid_client`: the client didn't authenticate. Served with status 401.
    case invalidClient = "invalid_client"
    /// `invalid_grant`: the code or refresh token is wrong, expired or revoked.
    case invalidGrant = "invalid_grant"
    /// `unauthorized_client`: the client may not use this grant.
    case unauthorizedClient = "unauthorized_client"
    /// `unsupported_grant_type`: the server doesn't know the grant.
    case unsupportedGrantType = "unsupported_grant_type"
    /// `invalid_scope`: the scope is wrong or too wide.
    case invalidScope = "invalid_scope"
}

/// Why a resource server refused a bearer token (RFC 6750 §3.1).
///
/// Conformances:
/// - `Sendable`, so a response that names it can cross tasks.
public enum BearerTokenError: String, Sendable {
    /// `invalid_request`, served with status 400.
    case invalidRequest = "invalid_request"
    /// `invalid_token`: expired, revoked or wrong. Served with status 401.
    case invalidToken = "invalid_token"
    /// `insufficient_scope`, served with status 403.
    case insufficientScope = "insufficient_scope"
}

@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
extension StubResponse {
    /// A token endpoint's success (RFC 6749 §5.1): status 200, the token JSON, and
    /// `Cache-Control: no-store` with `Pragma: no-cache`. Fields left `nil` are left out.
    public static func oauthToken(
        access: String,
        refresh: String? = nil,
        expiresIn: Int? = nil,
        scope: String? = nil,
        tokenType: String = "Bearer"
    ) -> Self {
        let token = TokenBody(
            accessToken: access,
            tokenType: tokenType,
            expiresIn: expiresIn,
            refreshToken: refresh,
            scope: scope
        )
        return authJSON(token, status: 200)
    }

    /// A token endpoint's error (RFC 6749 §5.2): status 400, or 401 for
    /// ``OAuthErrorCode/invalidClient``, with the error JSON, such as
    /// `{"error":"invalid_grant"}`. An invalid client also gets the Basic challenge
    /// `WWW-Authenticate: Basic realm="oauth"`, which §5.2 asks for when the client sent Basic.
    public static func oauthError(_ code: OAuthErrorCode, description: String? = nil) -> Self {
        let body = ErrorBody(error: code.rawValue, errorDescription: description)
        guard code == .invalidClient else {
            return authJSON(body, status: 400)
        }
        return authJSON(body, status: 401, challenge: #"Basic realm="oauth""#)
    }

    /// A resource server's refusal of a bearer token (RFC 6750 §3): status 401 for
    /// ``BearerTokenError/invalidToken``, 403 for ``BearerTokenError/insufficientScope`` and 400
    /// for ``BearerTokenError/invalidRequest``, with `WWW-Authenticate: Bearer error="..."`. A
    /// `description` keeps only the characters RFC 6750 §3 allows in the challenge: printable
    /// ASCII but `"` and `\`.
    public static func unauthorized(_ error: BearerTokenError, description: String? = nil) -> Self {
        let statuses: [BearerTokenError: Int] = [.invalidRequest: 400, .invalidToken: 401, .insufficientScope: 403]
        let allowed = description.map { text in text.unicodeScalars.filter(isAllowedInChallenge) }
        let detail =
            allowed.map { scalars in ", error_description=\"\(String(String.UnicodeScalarView(scalars)))\"" } ?? ""
        let challenge = "Bearer error=\"\(error.rawValue)\"\(detail)"
        let headers = ["WWW-Authenticate": challenge]
        return Self(status: statuses[error] ?? 401, headers: headers)
    }

    /// Whether `scalar` may stand in a challenge's quoted `error_description` (RFC 6750 §3).
    private static func isAllowedInChallenge(_ scalar: Unicode.Scalar) -> Bool {
        let printable: ClosedRange<UInt32> = 0x20...0x7E
        let quote: UInt32 = 0x22
        let backslash: UInt32 = 0x5C
        return printable.contains(scalar.value) && scalar.value != quote && scalar.value != backslash
    }

    /// `body` as JSON with `status`, marked as never to be cached, as RFC 6749 asks of every
    /// token endpoint answer, with `challenge` as its `WWW-Authenticate` header when given.
    private static func authJSON(_ body: some Encodable, status: Int, challenge: String? = nil) -> Self {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        // Not `json(_:status:encoder:sourceLocation:)`: its `#_sourceLocation` default would expand
        // here, in the library, and a framework Xcode builds has no Swift Testing macro plugin.
        // `TokenBody` and `ErrorBody` hold only strings and numbers, which always encode, so the
        // empty body is never used.
        let encoded = (try? encoder.encode(body)) ?? Data()
        let cacheHeaders = ["Content-Type": "application/json", "Cache-Control": "no-store", "Pragma": "no-cache"]
        let challengeHeaders = challenge.map { value in ["WWW-Authenticate": value] } ?? [:]
        let headers = cacheHeaders.merging(challengeHeaders) { cacheValue, _ in cacheValue }
        return Self(status: status, headers: headers, body: encoded)
    }
}

/// The JSON of a token endpoint's success.
///
/// Conformances:
/// - `Encodable`, so it is written as JSON with the standard's field names.
private struct TokenBody: Encodable {
    /// The JSON field names of RFC 6749 §5.1.
    ///
    /// Conformances:
    /// - `String` raw values and `CodingKey`, so each property is written under the standard's
    ///   field name.
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
    }

    /// `access_token`.
    let accessToken: String
    /// `token_type`.
    let tokenType: String
    /// `expires_in`, in seconds.
    let expiresIn: Int?
    /// `refresh_token`.
    let refreshToken: String?
    /// `scope`.
    let scope: String?
}

/// The JSON of a token endpoint's error.
///
/// Conformances:
/// - `Encodable`, so it is written as JSON with the standard's field names.
private struct ErrorBody: Encodable {
    /// The JSON field names of RFC 6749 §5.2.
    ///
    /// Conformances:
    /// - `String` raw values and `CodingKey`, so each property is written under the standard's
    ///   field name.
    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
    }

    /// `error`.
    let error: String
    /// `error_description`.
    let errorDescription: String?
}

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
    /// `{"error":"invalid_grant"}`.
    public static func oauthError(_ code: OAuthErrorCode, description: String? = nil) -> Self {
        let status = code == .invalidClient ? 401 : 400
        return authJSON(ErrorBody(error: code.rawValue, errorDescription: description), status: status)
    }

    /// A resource server's refusal of a bearer token (RFC 6750 §3): status 401 for
    /// ``BearerTokenError/invalidToken``, 403 for ``BearerTokenError/insufficientScope`` and 400
    /// for ``BearerTokenError/invalidRequest``, with `WWW-Authenticate: Bearer error="..."`.
    public static func unauthorized(_ error: BearerTokenError, description: String? = nil) -> Self {
        let statuses: [BearerTokenError: Int] = [.invalidRequest: 400, .invalidToken: 401, .insufficientScope: 403]
        let detail = description.map { text in ", error_description=\"\(text)\"" } ?? ""
        let challenge = "Bearer error=\"\(error.rawValue)\"\(detail)"
        let headers = ["WWW-Authenticate": challenge]
        return Self(status: statuses[error] ?? 401, headers: headers)
    }

    /// `body` as JSON with `status`, marked as never to be cached, as RFC 6749 asks of every
    /// token endpoint answer.
    private static func authJSON(_ body: some Encodable, status: Int) -> Self {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let response = json(body, status: status, encoder: encoder)
        let headers = ["Content-Type": "application/json", "Cache-Control": "no-store", "Pragma": "no-cache"]
        return Self(status: status, headers: headers, body: response.body)
    }
}

/// The JSON of a token endpoint's success.
///
/// Conformances:
/// - `Encodable`, so it is written as JSON with the standard's field names.
private struct TokenBody: Encodable {
    /// The JSON field names of RFC 6749 §5.1.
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
    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
    }

    /// `error`.
    let error: String
    /// `error_description`.
    let errorDescription: String?
}

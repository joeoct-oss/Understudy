//
//  OAuthTokenRequest.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A call to an OAuth 2 token endpoint, read from its form body (RFC 6749 §4 and §6): the grant
/// it asks for, the scope, and the client, whether it sent its id in a Basic header or in the
/// body.
///
/// ```swift
/// tokenRoute.willReturn(.oauthToken(access: "new", refresh: "second"), when: { request in
///     request.oauthTokenRequest?.grant == .refreshToken("first")
/// })
/// ```
///
/// Conformances:
/// - `Equatable`, so a test compares what the client asked for.
/// - `Sendable`: it stores only strings.
public struct OAuthTokenRequest: Equatable, Sendable {
    /// The grant a token request asks for, by its `grant_type`. A grant with no case of its own
    /// reads as ``other(_:)``, and no 2.x version adds a case, so a `switch` over them keeps
    /// compiling. Read any other field the body sent with ``RecordedRequest/formValue(_:)``.
    ///
    /// Conformances:
    /// - `Equatable`, so a condition compares the grant the client sent.
    /// - `Sendable`: it stores only strings.
    public enum Grant: Equatable, Sendable {
        /// `refresh_token`, with the refresh token (RFC 6749 §6).
        case refreshToken(String)
        /// `authorization_code`, with the code, the redirect URI and the PKCE code verifier when
        /// sent (RFC 6749 §4.1.3, RFC 7636 §4.5).
        case authorizationCode(code: String, redirectURI: String?, codeVerifier: String?)
        /// `client_credentials` (RFC 6749 §4.4).
        case clientCredentials
        /// `password`, with the user's name and password (RFC 6749 §4.3).
        case password(username: String, password: String)
        /// Any other `grant_type`, as it was sent.
        case other(String)
    }

    /// The grant the request asks for.
    public let grant: Grant

    /// The `scope` the request asks for, if it sent one.
    public let scope: String?

    /// The client's id, from a Basic header or else from `client_id` in the body.
    public let clientID: String?

    /// The client's secret, from a Basic header or else from `client_secret` in the body.
    public let clientSecret: String?

    /// Creates a token request, for a test that compares the one the client sent.
    public init(grant: Grant, scope: String? = nil, clientID: String? = nil, clientSecret: String? = nil) {
        self.grant = grant
        self.scope = scope
        self.clientID = clientID
        self.clientSecret = clientSecret
    }
}

extension RecordedRequest {
    /// The OAuth 2 token request in the form body, or `nil` when the body has no `grant_type`.
    public var oauthTokenRequest: OAuthTokenRequest? {
        guard let grantType = formValue("grant_type") else {
            return nil
        }
        let client = basicCredentials
        return OAuthTokenRequest(
            grant: grant(named: grantType),
            scope: formValue("scope"),
            clientID: client.map { credentials in formDecoded(credentials.user) } ?? formValue("client_id"),
            clientSecret: client.map { credentials in formDecoded(credentials.password) } ?? formValue("client_secret")
        )
    }

    /// The grant `grantType` names, with the fields the body sent for it.
    private func grant(named grantType: String) -> OAuthTokenRequest.Grant {
        switch grantType {
        case "refresh_token":
            return .refreshToken(formValue("refresh_token") ?? "")
        case "authorization_code":
            return authorizationCodeGrant()
        case "client_credentials":
            return .clientCredentials
        case "password":
            return .password(username: formValue("username") ?? "", password: formValue("password") ?? "")
        default:
            return .other(grantType)
        }
    }

    /// The authorization code grant, with the code, redirect URI and code verifier the body sent.
    private func authorizationCodeGrant() -> OAuthTokenRequest.Grant {
        .authorizationCode(
            code: formValue("code") ?? "",
            redirectURI: formValue("redirect_uri"),
            codeVerifier: formValue("code_verifier")
        )
    }
}

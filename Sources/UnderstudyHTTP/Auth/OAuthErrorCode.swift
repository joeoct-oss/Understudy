//
//  OAuthErrorCode.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

/// An OAuth 2 token endpoint's error code (RFC 6749 §5.2), or one another standard adds.
///
/// ```swift
/// tokenRoute.willReturn(.oauthError(.invalidGrant))
/// tokenRoute.willReturn(.oauthError(OAuthErrorCode(rawValue: "authorization_pending")))
/// ```
///
/// Conformances:
/// - `RawRepresentable`, so a code is made from, and read as, the name it is sent with.
/// - `Hashable`, so a test compares two codes, and an answer finds its status by code.
/// - `Sendable`, so a response that names it can cross tasks: it stores only a string.
/// - `CustomStringConvertible`, so a report names the code as it is sent.
public struct OAuthErrorCode: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    /// `invalid_request`: a parameter is missing or wrong.
    public static let invalidRequest = Self(rawValue: "invalid_request")
    /// `invalid_client`: the client didn't authenticate. Served with status 401.
    public static let invalidClient = Self(rawValue: "invalid_client")
    /// `invalid_grant`: the code or refresh token is wrong, expired or revoked.
    public static let invalidGrant = Self(rawValue: "invalid_grant")
    /// `unauthorized_client`: the client may not use this grant.
    public static let unauthorizedClient = Self(rawValue: "unauthorized_client")
    /// `unsupported_grant_type`: the server doesn't know the grant.
    public static let unsupportedGrantType = Self(rawValue: "unsupported_grant_type")
    /// `invalid_scope`: the scope is wrong or too wide.
    public static let invalidScope = Self(rawValue: "invalid_scope")

    /// The code's name, as it is sent.
    public let rawValue: String

    /// The code's name, as it is sent: `rawValue`.
    public var description: String {
        rawValue
    }

    /// Creates a code from its name, for one without a static value here.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

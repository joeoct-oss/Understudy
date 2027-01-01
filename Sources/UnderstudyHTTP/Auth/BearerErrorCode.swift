//
//  BearerErrorCode.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

/// Why a resource server refused a bearer token (RFC 6750 §3.1), or a reason another standard adds.
///
/// ```swift
/// profileRoute.willReturn(.unauthorized(.invalidToken))
/// profileRoute.willReturn(
///     .unauthorized(BearerErrorCode(rawValue: "insufficient_user_authentication"))
/// )
/// ```
///
/// Conformances:
/// - `RawRepresentable`, so a code is made from, and read as, the name it is sent with.
/// - `Hashable`, so a test compares two codes, and an answer finds its status by code.
/// - `Sendable`, so a response that names it can cross tasks: it stores only a string.
/// - `CustomStringConvertible`, so a report names the code as it is sent.
public struct BearerErrorCode: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    /// `invalid_request`, served with status 400.
    public static let invalidRequest = Self(rawValue: "invalid_request")
    /// `invalid_token`: expired, revoked or wrong. Served with status 401.
    public static let invalidToken = Self(rawValue: "invalid_token")
    /// `insufficient_scope`, served with status 403.
    public static let insufficientScope = Self(rawValue: "insufficient_scope")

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

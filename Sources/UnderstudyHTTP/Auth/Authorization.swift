//
//  Authorization.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The credentials in a request's `Authorization` header (RFC 7235), read by its scheme, which
/// matches in any case. A scheme with no case of its own reads as ``other(scheme:value:)``, and no
/// 2.x version adds a case, so a `switch` over them keeps compiling.
///
/// ```swift
/// profileRoute.willReturn(.status(401), when: { request in
///     request.authorization == .bearer("old")
/// })
/// ```
///
/// Conformances:
/// - `Equatable`, so a condition compares what the client sent.
/// - `Sendable`: it stores only strings.
public enum Authorization: Equatable, Sendable {
    /// A bearer token (RFC 6750).
    case bearer(String)
    /// A user and password, decoded from Basic's base64 (RFC 7617).
    case basic(user: String, password: String)
    /// Any other scheme, with the rest of the header as it was sent.
    case other(scheme: String, value: String)
}

/// A user and password from a Basic `Authorization` header.
///
/// Conformances:
/// - `Equatable`, so a condition compares what the client sent.
/// - `Sendable`: it stores only strings.
public struct BasicCredentials: Equatable, Sendable {
    /// The user, or a client's id.
    public let user: String

    /// The password, or a client's secret.
    public let password: String

    /// Creates credentials of `user` and `password`.
    public init(user: String, password: String) {
        self.user = user
        self.password = password
    }
}

extension RecordedRequest {
    /// The request's `Authorization` header, read by its scheme; `nil` when it has none. A Basic
    /// header whose credentials don't decode reads as ``Authorization/other(scheme:value:)``.
    public var authorization: Authorization? {
        guard let header = header("Authorization") else {
            return nil
        }
        let parts = header.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
        let scheme = parts.first.map(String.init) ?? ""
        let value = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        switch scheme.lowercased() {
        case "bearer":
            return .bearer(value)
        case "basic":
            return Self.basicAuthorization(scheme: scheme, value: value)
        default:
            return .other(scheme: scheme, value: value)
        }
    }

    /// The bearer token the request sent, or `nil` when it sent none.
    public var bearerToken: String? {
        guard case .bearer(let token) = authorization else {
            return nil
        }
        return token
    }

    /// The user and password of a Basic header, or `nil` when the request sent none.
    public var basicCredentials: BasicCredentials? {
        guard case .basic(let user, let password) = authorization else {
            return nil
        }
        return BasicCredentials(user: user, password: password)
    }

    /// A Basic header's credentials, or ``Authorization/other(scheme:value:)`` when `value`
    /// doesn't decode.
    private static func basicAuthorization(scheme: String, value: String) -> Authorization {
        guard let credentials = basicCredentials(decoding: value) else {
            return .other(scheme: scheme, value: value)
        }
        return .basic(user: credentials.user, password: credentials.password)
    }

    /// The user and password in Basic's base64 `encoded`, split at the first colon.
    private static func basicCredentials(decoding encoded: String) -> BasicCredentials? {
        guard
            let decoded = Data(base64Encoded: encoded).flatMap({ credentialBytes in
                String(bytes: credentialBytes, encoding: .utf8)
            }),
            let colon = decoded.firstIndex(of: ":")
        else {
            return nil
        }
        let password = decoded[decoded.index(after: colon)...]
        return BasicCredentials(user: String(decoded[..<colon]), password: String(password))
    }
}

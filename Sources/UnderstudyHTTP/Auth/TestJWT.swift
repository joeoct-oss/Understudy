//
//  TestJWT.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing

/// Unsigned JSON Web Tokens for tests of code that reads a token's expiry to refresh early.
///
/// ```swift
/// let soon = Date().addingTimeInterval(30)
/// let claims = ["sub": "ana"]
/// let accessToken = TestJWT.unsigned(expiresAt: soon, claims: claims)
/// tokenRoute.willReturn(.oauthToken(access: accessToken, refresh: "second"))
/// ```
///
/// The token is never signed (`alg: none`), and nothing here checks a signature: it is a test
/// value, kept in this test product so it can never ship in an app.
public enum TestJWT {
    /// An unsigned JWT whose payload holds `claims` and `exp`, `expiresAt` in whole seconds since
    /// 1970. A claim that doesn't encode as JSON fails the test at `sourceLocation`, and the
    /// token then carries only `exp`.
    public static func unsigned(
        expiresAt: Date,
        claims: [String: any Encodable & Sendable] = [:],
        sourceLocation: SourceLocation = #_sourceLocation
    ) -> String {
        let expiry = Int(expiresAt.timeIntervalSince1970)
        // `var` because `exp` goes in beside the test's claims.
        var payload = claims.mapValues(Claim.init)
        payload["exp"] = Claim(value: expiry)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let payloadJSON: Data
        do {
            payloadJSON = try encoder.encode(payload)
        } catch {
            Issue.record(error, "A test JWT claim didn't encode as JSON", sourceLocation: sourceLocation)
            payloadJSON = Data("{\"exp\":\(expiry)}".utf8)
        }
        let header = Data(#"{"alg":"none","typ":"JWT"}"#.utf8)
        return "\(base64URL(header)).\(base64URL(payloadJSON))."
    }

    /// `data` in base64url with no padding, as a JWT writes each part (RFC 7515 §2).
    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// One claim's value, whatever its type, so a payload of mixed values encodes as one object.
///
/// Conformances:
/// - `Encodable`, which encodes the value it holds.
private struct Claim: Encodable {
    /// The claim's value.
    let value: any Encodable

    /// Encodes the value as it is.
    func encode(to encoder: any Encoder) throws {
        try value.encode(to: encoder)
    }
}

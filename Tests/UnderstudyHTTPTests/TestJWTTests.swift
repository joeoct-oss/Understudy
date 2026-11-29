//
//  TestJWTTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyHTTP

/// A test JWT carries the expiry and claims the test chose, unsigned.
@Suite("Unsigned test JWTs")
struct TestJWTTests {
    /// The JSON object in a JWT part, decoded from base64url.
    private func decodedPart(_ part: Substring) throws -> [String: Any] {
        // `var` because the padding goes on after the characters are swapped back.
        var base64 = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        let data = try #require(Data(base64Encoded: base64))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("A JWT decoder reads the expiry and claims the test chose, with no signature")
    func testJWTCarriesTheChosenExpiry() throws {
        let expiry = Date(timeIntervalSince1970: 1_800_000_000.7)
        let claims: [String: any Encodable & Sendable] = ["sub": "ana", "admin": true, "level": 3]

        let token = TestJWT.unsigned(expiresAt: expiry, claims: claims)

        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        #expect(parts.count == 3)
        #expect(parts.last?.isEmpty == true)
        #expect(!token.contains("="))
        let header = try decodedPart(parts[0])
        let payload = try decodedPart(parts[1])
        #expect(header["alg"] as? String == "none")
        #expect(header["typ"] as? String == "JWT")
        #expect(payload["exp"] as? Int == 1_800_000_000)
        #expect(payload["sub"] as? String == "ana")
        #expect(payload["admin"] as? Bool == true)
        #expect(payload["level"] as? Int == 3)
    }

    @Test("A claim that doesn't encode fails the test at its line, and the token keeps the expiry")
    func claimThatDoesNotEncodeFailsTheTest() throws {
        let tokenSite = #_sourceLocation
        // `var` because `withKnownIssue`'s body sets it.
        var token = ""
        withKnownIssue {
            let claims = ["score": Double.nan]
            token = TestJWT.unsigned(
                expiresAt: Date(timeIntervalSince1970: 60),
                claims: claims,
                sourceLocation: tokenSite
            )
        } matching: { issue in
            issue.sourceLocation == tokenSite
        }

        let payload = try decodedPart(token.split(separator: ".")[1])
        #expect(payload["exp"] as? Int == 60)
        #expect(payload["score"] == nil)
    }
}

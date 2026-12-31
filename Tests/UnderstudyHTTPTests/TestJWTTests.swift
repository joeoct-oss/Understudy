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
    // The JSON object in a JWT part, decoded from base64url.
    private func decodedPart(_ part: Substring) throws -> [String: Any] {
        let data = Data(try decodedText(part).utf8)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // The text of a JWT part, decoded from base64url.
    private func decodedText(_ part: Substring) throws -> String {
        // `var` because the padding goes on after the characters are swapped back.
        var base64 = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        let data = try #require(Data(base64Encoded: base64))
        return try #require(String(bytes: data, encoding: .utf8))
    }

    @Test("A JWT decoder reads the expiry and claims the test chose, with no signature")
    func testJWTCarriesTheChosenExpiry() throws {
        let expiry = Date(timeIntervalSince1970: 1_800_000_000.7)
        let claims: [String: any Encodable & Sendable] = ["sub": "ana", "admin": true, "level": 3]

        let token = try TestJWT.unsigned(expiresAt: expiry, claims: claims)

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

    @Test("The claims are written in the order of their names, so the same claims give the same token")
    func sameClaimsGiveTheSameToken() throws {
        let names = ["aud", "azp", "email", "iss", "jti", "name", "nonce", "role", "scope", "sub"]
        let expiry = Date(timeIntervalSince1970: 1_800_000_000)
        // Added in turn from either end, so a dictionary has no reason to keep them in one order.
        let claims = Dictionary(uniqueKeysWithValues: names.map { name in (name, name) })
        let sameClaims = Dictionary(uniqueKeysWithValues: names.reversed().map { name in (name, name) })

        let token = try TestJWT.unsigned(expiresAt: expiry, claims: claims)
        let sameToken = try TestJWT.unsigned(expiresAt: expiry, claims: sameClaims)

        let payload = try decodedText(token.split(separator: ".")[1])
        let written = names.map { name in #""\#(name)":"\#(name)""# }
        let sorted = written[...2] + [#""exp":1800000000"#] + written[3...]
        let expected = sorted.joined(separator: ",")
        #expect(payload == "{\(expected)}")
        #expect(token == sameToken)
    }

    @Test("A claim that doesn't encode throws, with the encoder's error and the token's line")
    func unsignedJWTWithABadClaimThrows() throws {
        let tokenSite = #_sourceLocation
        let claims = ["score": Double.nan]

        let failure = encodingFailure {
            try TestJWT.unsigned(expiresAt: Date(timeIntervalSince1970: 60), claims: claims, sourceLocation: tokenSite)
        }

        let thrown = try #require(failure)
        #expect(thrown.underlyingError is EncodingError)
        #expect(thrown.sourceLocation == tokenSite)
    }
}

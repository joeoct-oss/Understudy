//
//  AuthTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyHTTP

/// The auth helpers read what a client sent and answer like an auth server, by the standards.
@Suite("Reading credentials and answering like an auth server")
struct AuthTests {
    // A request to the API with `body` and one `Authorization` header, when given.
    private func request(authorization: String, body: String = "") -> RecordedRequest {
        let headers = ["Authorization": authorization]
        return request(headers: headers, body: body)
    }

    // A request to the API with `headers` and `body`.
    private func request(headers: [String: String] = [:], body: String = "") -> RecordedRequest {
        RecordedRequest(
            method: .post,
            url: testURL("https://api.example.com/oauth/token"),
            headers: headers,
            body: Data(body.utf8)
        )
    }

    // `text` in base64, as Basic sends credentials.
    private func base64(_ text: String) -> String {
        Data(text.utf8).base64EncodedString()
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("Authorization reads Bearer and Basic in any case, and any other scheme as sent")
    func authorizationParsesBearerAndBasicInAnyCase() {
        let schemes = ["bearer", "Bearer", "BEARER"]
        let tokens = schemes.map { scheme in request(authorization: "\(scheme) token-1").bearerToken }
        let lowercasedHeader = ["authorization": "Basic \(base64("ana:pass:word"))"]
        let basic = request(headers: lowercasedHeader)
        let undecodable = request(authorization: "Basic not-base64")
        let digest = request(authorization: "Digest username=\"ana\"")
        let sameToken = ["token-1", "token-1", "token-1"]

        #expect(tokens == sameToken)
        #expect(basic.basicCredentials == BasicCredentials(user: "ana", password: "pass:word"))
        #expect(basic.authorization == .basic(user: "ana", password: "pass:word"))
        #expect(basic.bearerToken == nil)
        #expect(undecodable.authorization == .other(scheme: "Basic", value: "not-base64"))
        #expect(digest.authorization == .other(scheme: "Digest", value: "username=\"ana\""))
        #expect(digest.basicCredentials == nil)
        #expect(request().authorization == nil)
        #expect(request(authorization: "Bearer").bearerToken == "")
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("Cookies and form fields read as names and decoded values")
    func cookiesAndFormFieldsRead() {
        let cookieHeader = ["Cookie": "session=abc; theme = dark; flag"]
        let sent = request(
            headers: cookieHeader,
            body: "name=Ana+Lee&city=S%C3%A3o&empty"
        )

        let cookieNames = ["session", "theme", "flag"]
        #expect(sent.cookies.map(\.name) == cookieNames)
        #expect(sent.cookie("theme") == "dark")
        #expect(sent.cookie("missing") == nil)
        #expect(sent.formValue("name") == "Ana Lee")
        #expect(sent.formValue("city") == "São")
        #expect(sent.formBody.last == NameValuePair(name: "empty", value: ""))
        #expect(request().cookies.isEmpty)
        #expect(request().formBody.isEmpty)
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A token request reads each grant, and the client from a Basic header or the body")
    func oauthTokenRequestReadsEachGrant() {
        let refresh = request(body: "grant_type=refresh_token&refresh_token=first&scope=profile")
        let basicHeader = ["Authorization": "Basic \(base64("app%20one:shh"))"]
        let code = request(
            headers: basicHeader,
            body: "grant_type=authorization_code&code=xyz&redirect_uri=app%3A%2F%2Fdone&code_verifier=verifier"
        )
        let client = request(body: "grant_type=client_credentials&client_id=app&client_secret=shh")
        let password = request(body: "grant_type=password&username=ana&password=pass")
        let other = request(body: "grant_type=urn:example:device")
        let bare = request(body: "grant_type=refresh_token&grant_type=authorization_code")

        #expect(refresh.oauthTokenRequest == OAuthTokenRequest(grant: .refreshToken("first"), scope: "profile"))
        let codeGrant = OAuthTokenRequest.Grant.authorizationCode(
            code: "xyz",
            redirectURI: "app://done",
            codeVerifier: "verifier"
        )
        #expect(code.oauthTokenRequest == OAuthTokenRequest(grant: codeGrant, clientID: "app one", clientSecret: "shh"))
        #expect(
            client.oauthTokenRequest
                == OAuthTokenRequest(grant: .clientCredentials, clientID: "app", clientSecret: "shh")
        )
        #expect(password.oauthTokenRequest?.grant == .password(username: "ana", password: "pass"))
        #expect(other.oauthTokenRequest?.grant == .other("urn:example:device"))
        #expect(bare.oauthTokenRequest?.grant == .refreshToken(""))
        #expect(
            request(body: "grant_type=authorization_code").oauthTokenRequest?.grant
                == .authorizationCode(code: "", redirectURI: nil, codeVerifier: nil)
        )
        #expect(request(body: "grant_type=password").oauthTokenRequest?.grant == .password(username: "", password: ""))
        #expect(request(body: "name=Ana").oauthTokenRequest == nil)
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("Token and error answers carry the standard's fields, status and caching headers")
    func oauthResponsesMatchTheStandard() throws {
        let token = StubResponse.oauthToken(access: "new", refresh: "second", expiresIn: 3_600, scope: "profile")
        let bare = StubResponse.oauthToken(access: "new")
        let grantError = StubResponse.oauthError(.invalidGrant, description: "revoked")
        let clientError = StubResponse.oauthError(.invalidClient)

        let tokenJSON =
            #"{"access_token":"new","expires_in":3600,"refresh_token":"second","#
            + #""scope":"profile","token_type":"Bearer"}"#
        #expect(String(bytes: token.body, encoding: .utf8) == tokenJSON)
        #expect(String(bytes: bare.body, encoding: .utf8) == #"{"access_token":"new","token_type":"Bearer"}"#)
        #expect(token.status == 200)
        #expect(token.headers["Cache-Control"] == "no-store")
        #expect(token.headers["Pragma"] == "no-cache")
        #expect(token.headers["Content-Type"] == "application/json")
        #expect(
            String(bytes: grantError.body, encoding: .utf8)
                == #"{"error":"invalid_grant","error_description":"revoked"}"#
        )
        #expect(grantError.status == 400)
        #expect(clientError.status == 401)
        let codes: [OAuthErrorCode] = [.invalidRequest, .unauthorizedClient, .unsupportedGrantType, .invalidScope]
        let badRequests = [400, 400, 400, 400]
        #expect(codes.map { code in StubResponse.oauthError(code).status } == badRequests)
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("An invalid client is challenged with Basic, and no other token error is challenged")
    func invalidClientIsChallengedWithBasic() {
        let clientError = StubResponse.oauthError(.invalidClient)
        let otherCodes: [OAuthErrorCode] = [
            .invalidRequest, .invalidGrant, .unauthorizedClient, .unsupportedGrantType, .invalidScope,
        ]
        let otherChallenges = otherCodes.map { code in StubResponse.oauthError(code).headers["WWW-Authenticate"] }

        #expect(clientError.headers["WWW-Authenticate"] == #"Basic realm="oauth""#)
        let noChallenges: [String?] = Array(repeating: nil, count: otherCodes.count)
        #expect(otherChallenges == noChallenges)
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A bearer error description drops the characters a challenge can't hold")
    func bearerDescriptionDropsCharactersAChallengeCantHold() {
        let refused = StubResponse.unauthorized(.insufficientScope, description: "needs \"admin\" \\ São\n")

        let challenge = #"Bearer error="insufficient_scope", error_description="needs admin  So""#
        #expect(refused.headers["WWW-Authenticate"] == challenge)
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("Basic client credentials are form-decoded: a plus is a space, and %2B a plus")
    func basicClientCredentialsAreFormDecoded() {
        let basicHeader = ["Authorization": "Basic \(base64("app+one:my%2Bsecret"))"]
        let sent = request(headers: basicHeader, body: "grant_type=client_credentials")

        #expect(sent.oauthTokenRequest?.clientID == "app one")
        #expect(sent.oauthTokenRequest?.clientSecret == "my+secret")
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A refused bearer token answers with its status and WWW-Authenticate challenge")
    func bearerRefusalsCarryTheirChallenge() {
        let expired = StubResponse.unauthorized(.invalidToken)
        let scoped = StubResponse.unauthorized(.insufficientScope, description: "needs admin")
        let malformed = StubResponse.unauthorized(.invalidRequest)

        #expect(expired.status == 401)
        #expect(expired.headers["WWW-Authenticate"] == #"Bearer error="invalid_token""#)
        #expect(scoped.status == 403)
        #expect(
            scoped.headers["WWW-Authenticate"] == #"Bearer error="insufficient_scope", error_description="needs admin""#
        )
        #expect(malformed.status == 400)
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A JSON answer that doesn't encode fails the test at its line and has an empty body")
    func jsonThatDoesNotEncodeFailsTheTest() {
        let answerSite = #_sourceLocation
        // `var` because `withKnownIssue`'s body sets it.
        var response = StubResponse.status(200)
        withKnownIssue {
            response = .json(Double.nan, sourceLocation: answerSite)
        } matching: { issue in
            issue.sourceLocation == answerSite
        }

        #expect(response.body.isEmpty)
    }
}

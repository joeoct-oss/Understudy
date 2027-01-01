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

    @Test("Cookies read by name, in the order sent")
    func cookiesReadByName() {
        let cookieHeader = ["Cookie": "session=abc; theme = dark; flag"]
        let sent = request(headers: cookieHeader)
        let cookieNames = ["session", "theme", "flag"]

        #expect(sent.cookies.map(\.name) == cookieNames)
        #expect(sent.cookie("theme") == "dark")
        #expect(sent.cookie("missing") == nil)
        #expect(request().cookies.isEmpty)
    }

    @Test("Form fields read by name, their values decoded")
    func formFieldsReadDecoded() {
        let sent = request(body: "name=Ana+Lee&city=S%C3%A3o&empty")

        #expect(sent.formValue("name") == "Ana Lee")
        #expect(sent.formValue("city") == "São")
        #expect(sent.formBody.last == NameValuePair(name: "empty", value: ""))
        #expect(request().formBody.isEmpty)
    }

    @Test("A cookie or a form field with no name keeps its value, and an empty one is no crash")
    func namelessPairsAreRead() {
        let cookieHeader = ["Cookie": "=abc; ="]
        let sent = request(headers: cookieHeader, body: "=Ana&=")

        let cookies = [NameValuePair(name: "", value: "abc"), NameValuePair(name: "", value: "")]
        let fields = [NameValuePair(name: "", value: "Ana"), NameValuePair(name: "", value: "")]
        #expect(sent.cookies == cookies)
        #expect(sent.formBody == fields)
    }

    @Test("A token request reads each grant with its fields and scope")
    func tokenRequestReadsEachGrant() {
        let refresh = request(body: "grant_type=refresh_token&refresh_token=first&scope=profile")
        let code = request(
            body: "grant_type=authorization_code&code=xyz&redirect_uri=app%3A%2F%2Fdone&code_verifier=verifier"
        )
        let password = request(body: "grant_type=password&username=ana&password=pass")
        let other = request(body: "grant_type=urn:example:device")

        #expect(refresh.oauthTokenRequest == OAuthTokenRequest(grant: .refreshToken("first"), scope: "profile"))
        let codeGrant = OAuthTokenRequest.Grant.authorizationCode(
            code: "xyz",
            redirectURI: "app://done",
            codeVerifier: "verifier"
        )
        #expect(code.oauthTokenRequest == OAuthTokenRequest(grant: codeGrant))
        #expect(password.oauthTokenRequest?.grant == .password(username: "ana", password: "pass"))
        #expect(other.oauthTokenRequest?.grant == .other("urn:example:device"))
        #expect(request(body: "name=Ana").oauthTokenRequest == nil)
    }

    @Test("A token request reads the client from a Basic header or the body")
    func tokenRequestReadsTheClient() {
        let basicHeader = ["Authorization": "Basic \(base64("app%20one:shh"))"]
        let inTheHeader = request(headers: basicHeader, body: "grant_type=client_credentials")
        let inTheBody = request(body: "grant_type=client_credentials&client_id=app&client_secret=shh")

        #expect(
            inTheHeader.oauthTokenRequest
                == OAuthTokenRequest(grant: .clientCredentials, clientID: "app one", clientSecret: "shh")
        )
        #expect(
            inTheBody.oauthTokenRequest
                == OAuthTokenRequest(grant: .clientCredentials, clientID: "app", clientSecret: "shh")
        )
    }

    @Test("A token request with a grant's fields missing reads them empty, and the first grant when it names two")
    func incompleteTokenRequestStillReads() {
        let bare = request(body: "grant_type=refresh_token&grant_type=authorization_code")
        let bareCode = request(body: "grant_type=authorization_code")
        let barePassword = request(body: "grant_type=password")

        #expect(bare.oauthTokenRequest?.grant == .refreshToken(""))
        #expect(
            bareCode.oauthTokenRequest?.grant == .authorizationCode(code: "", redirectURI: nil, codeVerifier: nil)
        )
        #expect(barePassword.oauthTokenRequest?.grant == .password(username: "", password: ""))
    }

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

    @Test("A bearer error description drops the characters a challenge can't hold")
    func bearerDescriptionDropsCharactersAChallengeCantHold() {
        let refused = StubResponse.unauthorized(.insufficientScope, description: "needs \"admin\" \\ São\n")

        let challenge = #"Bearer error="insufficient_scope", error_description="needs admin  So""#
        #expect(refused.headers["WWW-Authenticate"] == challenge)
    }

    @Test("A token endpoint can answer with a code from a later standard, as a bad request")
    func tokenErrorsTakeCodesFromLaterStandards() {
        let pending = OAuthErrorCode(rawValue: "authorization_pending")
        let answer = StubResponse.oauthError(pending)

        #expect(answer.status == 400)
        #expect(String(bytes: answer.body, encoding: .utf8) == #"{"error":"authorization_pending"}"#)
        #expect(pending.description == "authorization_pending")
        #expect(OAuthErrorCode(rawValue: "invalid_grant") == .invalidGrant)
    }

    @Test("A resource server can refuse a token with a code from a later standard, as unauthorized")
    func bearerRefusalsTakeCodesFromLaterStandards() {
        let stepUp = BearerErrorCode(rawValue: "insufficient_user_authentication")
        let answer = StubResponse.unauthorized(stepUp)

        #expect(answer.status == 401)
        #expect(answer.headers["WWW-Authenticate"] == #"Bearer error="insufficient_user_authentication""#)
        #expect(stepUp.description == "insufficient_user_authentication")
        #expect(BearerErrorCode(rawValue: "invalid_token") == .invalidToken)
    }

    @Test("A bearer error code drops the characters a challenge can't hold")
    func bearerCodeDropsCharactersAChallengeCantHold() {
        let answer = StubResponse.unauthorized(BearerErrorCode(rawValue: "made\"_up"))

        #expect(answer.headers["WWW-Authenticate"] == #"Bearer error="made_up""#)
    }

    @Test("Basic client credentials are form-decoded: a plus is a space, and %2B a plus")
    func basicClientCredentialsAreFormDecoded() {
        let basicHeader = ["Authorization": "Basic \(base64("app+one:my%2Bsecret"))"]
        let sent = request(headers: basicHeader, body: "grant_type=client_credentials")

        #expect(sent.oauthTokenRequest?.clientID == "app one")
        #expect(sent.oauthTokenRequest?.clientSecret == "my+secret")
    }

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
}

# Test a token refresh

Hold the refresh while several requests get a 401, and check that they share it and retry with the new token.

## Overview

A refresh-token race is hard to test against a real server, because the test can't choose what arrives first. With a ``StubServer`` the test holds the refresh until every 401 is in, then lets it go.

This test uses an `APIClient` that sends its access token with each request, refreshes it once on a 401 and tries again. Its code is in [APIClient.swift](https://github.com/joeoct-oss/Understudy/blob/main/Tests/UnderstudyHTTPTests/Fixtures/APIClient.swift), and the whole test in [RefreshTokenTests.swift](https://github.com/joeoct-oss/Understudy/blob/main/Tests/UnderstudyHTTPTests/RefreshTokenTests.swift).

### Script both tokens

The profile route refuses the old token and accepts the new one:

```swift
let profileRoute = server.route(.get, "/me")
profileRoute.willReturn(
    .unauthorized(.invalidToken),
    when: { request in request.bearerToken == "old" }
)
profileRoute.willReturn(
    try .json(User(name: "Ana")),
    when: { request in request.bearerToken == "new" }
)
let tokenRoute = server.route(.post, "/oauth/token")
let heldRefresh = tokenRoute.holdNextCall()
```

### Hold the refresh while the requests fail

Start three requests, wait for the refresh to arrive, then for each request's 401. Only then answer the refresh:

```swift
async let firstProfile = apiClient.currentUser()
async let secondProfile = apiClient.currentUser()
async let thirdProfile = apiClient.currentUser()

let refreshRequest = await heldRefresh.arrived(within: requestWindow)
for _ in 1...3 {
    _ = await profileRoute.nextCall(within: requestWindow)
}
heldRefresh.resume(
    returning: .oauthToken(
        access: "new",
        refresh: "second",
        expiresIn: 3_600
    )
)
let users = try await [firstProfile, secondProfile, thirdProfile]
```

`requestWindow` is a constant the tests share, `let requestWindow = 60.0`: how many seconds to wait for a request that should come. A wait ends as soon as the request arrives, so only a failing test takes that long.

### Check the flow

One refresh with the right grant, three retries with the new token, and the new tokens saved. `tokenStore` is a spy `@GenerateSpies` wrote for the app's own `TokenStore` protocol, and `.verifiesMocks` on the test checks each `expect` when the test ends:

```swift
tokenRoute.expect(times: 1)
profileRoute.expect(
    times: 3,
    where: { request in request.bearerToken == "old" }
)
profileRoute.expect(
    times: 3,
    where: { request in request.bearerToken == "new" }
)
tokenStore.saveSpy.expect(
    Tokens(access: "new", refresh: "second")
)
```

### The auth helpers

They follow the standards, RFC 6749 and RFC 6750, so a test reads the intent and not the wire format.

What a ``RecordedRequest`` reads:

- `bearerToken`, `basicCredentials` and `authorization`, from the `Authorization` header in any letter case.
- `oauthTokenRequest`, a token endpoint call's grant (a refresh token, an authorization code with its PKCE verifier, client credentials or a password), its scope and its client, from a Basic header or the body.

What a ``StubResponse`` answers:

- ``StubResponse/oauthToken(access:refresh:expiresIn:scope:tokenType:)`` for new tokens.
- ``StubResponse/oauthError(_:description:)``, such as `.oauthError(.invalidGrant)`, for a refresh the server refuses.
- ``StubResponse/unauthorized(_:description:)``, such as `.unauthorized(.invalidToken)`, for a 401 with its `WWW-Authenticate` header.

For code that reads `exp` to refresh early, ``TestJWT`` makes an unsigned token with the expiry and claims you give it. It lives in this test product, so it never ships in an app.

## See Also

- <doc:AnswerByWhatTheRequestHolds>
- [Test code that waits](https://understudy.yousefmohamed.com/documentation/understudy/testcodethatwaits/)
- [Test retries and timeouts](https://understudy.yousefmohamed.com/documentation/understudy/testretriesandtimeouts/)

# ``UnderstudyHTTP``

Test the code that talks to `URLSession` against scripted routes, with no network.

## Overview

A ``StubServer`` stands in for the server your network layer calls. The test gives the code under test the server's `URLSession`, scripts what each route answers, and checks the requests that reached it. The requests go through a real `URLSession`, so the code under test runs as it does in the app, and each server's sessions reach only that server, so tests run in parallel. It runs on Apple platforms and Linux, and builds for Android. It isn't available on Wasm, whose Foundation has no `URLSession`.

Each route is a ``StubServer/Route``, a `ThrowingSpy` from [Understudy](https://understudy.yousefmohamed.com/documentation/understudy/), so a route answers and records its calls the way any spy does: script it with `willReturn` or `willAnswer`, hold a request with `holdNextCall()`, and check its calls with `expect`.

New here? Start with <doc:StubYourFirstRequest>. Each guide after it answers one question with a worked example.

## Topics

### Guides

- <doc:StubYourFirstRequest>
- <doc:AnswerByWhatTheRequestHolds>
- <doc:TestATokenRefresh>
- <doc:TestABodyThatArrivesInParts>
- <doc:TestADownload>
- <doc:FollowARedirect>
- <doc:WhatDiffersByPlatform>

### The server and its routes

- ``StubServer``
- ``HTTPMethod``

### Requests

- ``RecordedRequest``
- ``NameValuePair``

### Responses

- ``StubResponse``
- ``StubBodyStream``
- ``StubPartNotSent``
- ``StubEncodingFailed``

### Auth helpers

- ``Authorization``
- ``BasicCredentials``
- ``OAuthTokenRequest``
- ``OAuthErrorCode``
- ``BearerTokenError``
- ``TestJWT``

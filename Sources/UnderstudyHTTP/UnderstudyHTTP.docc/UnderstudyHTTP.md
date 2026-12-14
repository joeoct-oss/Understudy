# ``UnderstudyHTTP``

Test the code that talks to `URLSession` against scripted routes, with no network.

## Overview

A ``StubServer`` stands in for the server your network layer calls. The test gives the code under test the server's `URLSession`, scripts what each route answers, and checks the requests that reached it. The requests go through a real `URLSession`, so the code under test runs as it does in the app, and each server's sessions reach only that server, so tests run in parallel. It runs on every platform the package does, Linux included.

Each route is a ``StubServer/Route``, a `ThrowingSpy` from [Understudy](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy), so a route answers and records its calls the way any spy does: script it with `willReturn` or `willAnswer`, hold a request with `holdNextCall()`, and check its calls with `expect`. Add `UnderstudyHTTP` to your test target next to `Understudy`.

A route keeps each request it answered as a ``RecordedRequest``, which reads the parts a test checks: its method, URL, headers and body, and the credentials in its `Authorization` header. Its answer is a ``StubResponse``. The auth helpers read and answer the requests of sign-in flows, such as an OAuth 2 token refresh or a bearer token the server refuses.

## Topics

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

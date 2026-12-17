# ``UnderstudyHTTP``

Test the code that talks to `URLSession` against scripted routes, with no network.

## Overview

A ``StubServer`` stands in for the server your network layer calls. The test gives the code under test the server's `URLSession`, scripts what each route answers, and checks the requests that reached it. The requests go through a real `URLSession`, so the code under test runs as it does in the app, and each server's sessions reach only that server, so tests run in parallel. It runs on every platform the package does, Linux included.

Each route is a ``StubServer/Route``, a `ThrowingSpy` from [Understudy](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy), so a route answers and records its calls the way any spy does: script it with `willReturn` or `willAnswer`, hold a request with `holdNextCall()`, and check its calls with `expect`. Add `UnderstudyHTTP` to your test target next to `Understudy`.

A route keeps each request it answered as a ``RecordedRequest``, which reads the parts a test checks: its method, URL, headers and body, and the credentials in its `Authorization` header. Its answer is a ``StubResponse``. A body can arrive in parts, for code that reads it as it comes, such as server-sent events: ``StubResponse/parts(_:status:headers:)`` and its kin script the parts up front, and a ``StubBodyStream`` lets the test send each part and check what the code did with it before the next. A route answers a download task as it answers a data task: the answer's body becomes the downloaded file on every platform, and a body in parts arrives as progress, with the total from the `Content-Length` the server adds. On Linux, where Foundation gives a stub's download no file of its own, the stub writes the file and records it where Foundation looks for it; if a later Foundation moves that record, the download fails with `URLError(.cannotCreateFile)` and fails the test, saying why. The auth helpers read and answer the requests of sign-in flows, such as an OAuth 2 token refresh or a bearer token the server refuses.

### Answers by the request's body

A `when:` condition picks an answer by the body the code under test sent. For a JSON body, ``RecordedRequest/jsonField(_:)`` reads one value by its path, and ``RecordedRequest/hasJSONBody(containing:)`` checks several fields at once, whatever else the body holds; for a form body, ``RecordedRequest/formValue(_:)`` reads a field:

```swift
let loginRoute = server.route(.post, "/login")
loginRoute.willReturn(try .json(["token": "good"]), when: { request in
    request.hasJSONBody(containing: ["username": "ada", "remember": true])
})
loginRoute.willReturn(.status(401), when: { request in request.jsonField("username") == "mallory" })
let tokenRoute = server.route(.post, "/token")
tokenRoute.willReturn(.status(400), when: { request in request.formValue("grant_type") != "refresh_token" })
```

A value is a ``RecordedRequest/JSONValue``, which compares with Swift literals; a number keeps the text it was sent with, so an id above 2^53 keeps every digit, and numbers compare by value. ``RecordedRequest/hasJSONBody(equalTo:using:sourceLocation:)`` compares the whole body with a value's JSON, whatever its key order and spacing. It throws ``StubEncodingFailed`` when the value doesn't encode, so it goes in `willAnswer`, since a `when:` condition can't throw.

On Linux the body of `URLSession.upload(for:from:)` never reaches the stub, so it records as empty there: a condition reads no field from it, so one that asks for a field's value is false, while one that asks for a value to differ, such as `formValue("grant_type") != "refresh_token"`, is true.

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

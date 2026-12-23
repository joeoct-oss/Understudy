# Follow a redirect

Answer with a redirect the session follows, and read the request each route got.

## Overview

A route answers with ``StubResponse/redirect(to:status:)`` when the code under test relies on a redirect: an API that moved a resource, a download link that goes on to storage, or a delegate that refuses a redirect to another host. The session sends the new request to the same server, where the route that matches it answers and records it:

```swift
let server = StubServer()
let oldRoute = server.route(.get, "/v1/profile")
oldRoute.willReturn(
    .redirect(to: "/v2/profile", status: 308)
)
let newRoute = server.route(.get, "/v2/profile")
let profile = ["name": "Ada"]
newRoute.willReturn(try .json(profile))
```

A plain `.status(302)` with a `Location` header isn't followed: the code under test gets it as it is.

### What the new request holds

It is the one a real session sends:

- 301 and 302 turn a `POST` into a `GET`. 303 turns any method but `HEAD` into a `GET`. 307 and 308 keep the method and body.
- A request turned into a `GET` loses the headers that describe its body, such as `Content-Type`.
- A redirect to another scheme, host or port drops `Authorization` and `Cookie`, as browsers do.

A new request no route matches, such as one to a host the server has no route for, fails and is reported at ``StubServer/verify()``.

### When a delegate decides

A delegate's `urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)` decides first. A refusal hands the code the 3xx with its `Location`, as a plain `.status(302)` always does.

When a delegate has that method, the stub follows the redirect itself instead of leaving it to the session. The same happens for every redirect on Linux. Two things differ then: the task's `currentRequest` keeps the first request, and a loop stops after 20 redirects with `URLError(.httpTooManyRedirects)`. <doc:WhatDiffersByPlatform> has the rest.

## See Also

- ``StubResponse/redirect(to:status:)``
- <doc:StubYourFirstRequest>

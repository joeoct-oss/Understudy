# Answer by what the request holds

Pick a route's answer by a header, a query item or the body the code under test sent.

## Overview

A route matches a method and a path. Anything finer is a condition on an answer, with `willReturn(_:when:)`. Script the answer for every other request first, since a plain `willReturn` drops the conditions set before it:

```swift
profileRoute.willReturn(.status(401))
profileRoute.willReturn(
    .status(200),
    when: { request in request.bearerToken == "good" }
)
```

A condition reads anything a ``RecordedRequest`` holds: its `url`, `header(_:)` in any letter case, `cookies`, and the credentials the auth helpers read.

### A JSON body

``RecordedRequest/hasJSONBody(containing:)`` checks several fields at once, whatever else the body holds, and ``RecordedRequest/jsonField(_:)`` reads one value by its path, such as `"user.name"` or `"items.0.id"`. No test declares a `Decodable` type just to read a field:

```swift
let loginRoute = server.route(.post, "/login")
let newSession = ["token": "good"]
loginRoute.willReturn(
    try .json(newSession),
    when: { request in
        request.hasJSONBody(
            containing: ["username": "ada", "remember": true]
        )
    }
)
loginRoute.willReturn(
    .status(401),
    when: { request in
        request.jsonField("username") == "mallory"
    }
)
```

A value is a ``RecordedRequest/JSONValue``, which compares with Swift literals. A number keeps the text it was sent with, so an id above 2^53 keeps every digit, and numbers compare by value.

``RecordedRequest/hasJSONBody(equalTo:using:sourceLocation:)`` compares the whole body with a value's JSON, whatever its key order and spacing. It throws ``StubEncodingFailed`` when the value doesn't encode, so it goes in `willAnswer`, since a `when:` condition can't throw.

### A form body

``RecordedRequest/formValue(_:)`` reads a field of a form the same way:

```swift
tokenRoute.willReturn(.oauthToken(access: "new"))
tokenRoute.willReturn(
    .status(400),
    when: { request in
        request.formValue("grant_type") != "refresh_token"
    }
)
```

### Work the answer out

When the answer depends on the request's values, compute it with `willAnswer`:

```swift
orderRoute.willAnswer { request in
    guard let product = request.jsonField("product") else {
        return .status(422)
    }
    let receipt = ["isLamp": product == "lamp"]
    return try .json(receipt)
}
```

> Important: On Linux the body of `URLSession.upload(for:from:)` never reaches the stub, so it records as empty there. A condition that asks for a field's value is then false, and one that asks for a value to differ, such as `formValue("grant_type") != "refresh_token"`, is true. Send the body in the request's `httpBody` with `data(for:)` to test it on every platform.

## See Also

- <doc:StubYourFirstRequest>
- ``RecordedRequest``
- [Script answers by argument](https://understudy.yousefmohamed.com/documentation/understudy/scriptanswersbyargument/)

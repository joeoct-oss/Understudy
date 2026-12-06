# Decode and serve recorded JSON

Keep what the server sends in a JSON file next to your tests, decode it in the model tests and answer with it in the network tests, so both read one copy.

## Overview

A test that encodes a Swift value to stand in for a server response proves that your types decode what your types encode, not what the server sends. Save a real response as a file in your test target instead, and read it with ``Fixture``.

Add the folder to the test target's resources in `Package.swift`:

<!-- not compiled: a package manifest -->
```swift
.testTarget(
    name: "AppTests",
    dependencies: [
        "App",
        .product(
            name: "Understudy",
            package: "Understudy"
        ),
        .product(
            name: "UnderstudyHTTP",
            package: "Understudy"
        ),
    ],
    resources: [.copy("Fixtures")]
)
```

`.copy` keeps the folder's subfolders, so two files can share a name in different folders; `.process` works too and puts every file at the top. Only the test target can name its bundle, `.module`, so the test passes it in.

### Decode a file

``Fixture/decode(_:named:in:decoder:sourceLocation:)`` reads the file by its name, without `.json`, from any folder of the resources, and decodes it:

```swift
let profile = try Fixture.decode(
    Profile.self,
    named: "profile",
    in: .module
)

#expect(profile.name == "Ana")
```

Give it the decoder your app uses, with the same strategies:

```swift
let decoder = JSONDecoder()
decoder.keyDecodingStrategy = .convertFromSnakeCase
decoder.dateDecodingStrategy = .iso8601

let subscriber = try Fixture.decode(
    Subscriber.self,
    named: "subscriber",
    in: .module,
    decoder: decoder
)

#expect(subscriber.address.city == "Cairo")
```

A file that doesn't decode throws ``FixtureDecodingFailed``, which names the file and the key where decoding stopped, such as `user.address.city` or `items[1].quantity`. A name that finds no file throws ``FixtureNotFound``, which lists the `.json` files the bundle does hold, or says it holds none and shows the `resources:` line. A name that files in several folders share throws ``FixtureNameAmbiguous``; give the folder too, such as `"v2/profile"`. Each error points at the line of the call. ``Fixture/data(named:in:sourceLocation:)`` gives the file's bytes, for a test that reads them another way.

### Answer a request with the same file

In `UnderstudyHTTP`, `StubResponse.fixture(named:in:status:headers:)` answers with the file's bytes exactly as they are, never decoded and encoded again, with `Content-Type: application/json` unless the test gives another:

<!-- not compiled: it needs UnderstudyHTTP and an app's API client; FixtureResponseTests serves a fixture the same way -->
```swift
let server = StubServer()
server.route(.get, "/me").willReturn(
    try .fixture(named: "profile", in: .module)
)
let apiClient = APIClient(session: server.session())

#expect(try await apiClient.currentUser().name == "Ana")
```

Inside a route's answer, such as `willAnswer { request in try .fixture(named: "profile", in: .module) }`, a name that finds no file, or several, is a broken stub: the server fails the request with `URLError(.badServerResponse)` and the test at the line that wrote the stub, as it does for a value that doesn't encode.

## See Also

- ``Fixture``

# Stub your first request

Give your network layer a real `URLSession` with no network behind it, script what the server answers, and check what your code asked for.

## Overview

A ``StubServer`` stands in for the server your code calls. It needs one thing from that code: the `URLSession` has to come in from outside, not from `URLSession.shared`. Here is a client that takes one, and turns any status but 200 into an error of its own:

```swift
struct WeatherClient {
    let session: URLSession

    func forecast(for city: String) async throws -> Forecast {
        guard
            let address = URL(
                string: "https://api.example.com/forecast"
            )
        else {
            throw URLError(.badURL)
        }
        let query = [URLQueryItem(name: "city", value: city)]
        let forecastAddress = address.appending(
            queryItems: query
        )
        let (body, response) = try await session.data(
            from: forecastAddress
        )
        let status = (response as? HTTPURLResponse)?.statusCode
        guard status == 200 else {
            throw WeatherError.serviceUnavailable
        }
        return try JSONDecoder().decode(
            Forecast.self,
            from: body
        )
    }
}
```

### Add the product

Add `UnderstudyHTTP` to your test target, next to `Understudy`:

<!-- not compiled: a package manifest -->
```swift
.testTarget(
    name: "AppTests",
    dependencies: [
        "App",
        .product(name: "Understudy", package: "Understudy"),
        .product(name: "UnderstudyHTTP", package: "Understudy"),
    ]
)
```

### Script an answer

Make a server, give a route its answer, and hand the client the server's session:

```swift
let server = StubServer()
let sunny = Forecast(city: "Cairo", degrees: 31)
server.route(.get, "/forecast")
    .willReturn(try .json(sunny))
let client = WeatherClient(session: server.session())

let forecast = try await client.forecast(for: "Cairo")

#expect(forecast == sunny)
```

The request goes through a real `URLSession`, so the client's own code, from building the address to decoding the body, runs as it does in the app. Code that builds its own session takes ``StubServer/configuration()`` instead.

The answers a route can give are on the ``StubResponse`` page: a status, JSON, data, a JSON file from the test target, a redirect, a body in parts and the answers of an OAuth 2 server.

### Test what goes wrong

A status the server refuses with is an answer like any other:

```swift
server.route(.get, "/forecast")
    .willReturn(.status(503))
let client = WeatherClient(session: server.session())

await #expect(throws: WeatherError.serviceUnavailable) {
    try await client.forecast(for: "Cairo")
}
```

A request that never reaches a server throws instead:

```swift
server.route(.get, "/forecast")
    .willThrow(URLError(.notConnectedToInternet))
```

### Check the request

Each route is a spy, so it keeps every request it answered as a ``RecordedRequest``:

```swift
#expect(forecastRoute.callCount == 1)
let request = try #require(forecastRoute.lastCall)
#expect(request.url.query == "city=Cairo")
```

`forecastRoute` is what `server.route(.get, "/forecast")` gives: asking for the same route again gives the same spy. Everything a `ThrowingSpy` does works on it, such as `willGiveNext`, `holdNextCall()`, `nextCall(within:)`, `expect` and `.verifiesMocks`. [Script a spy and read its calls](https://understudy.yousefmohamed.com/documentation/understudy/scriptaspyandreaditscalls/) shows the rest.

### How a route is matched

- A route matches a method and an exact path, on any host, or on one host with `host:`. A route for a host is matched before the same route for any host.
- Anything finer, such as a header or a query item, is a condition on an answer: see <doc:AnswerByWhatTheRequestHolds>.
- Each server's sessions reach only that server, so tests run in parallel with no `.serialized`.

### When a stub is missing or broken

The test fails at the line that made the stub, so a hole in a test is never mistaken for a scripted network failure:

- A request no route matches fails with a `URLError`, and the report lists the routes the server has.
- A request a route has no answer for fails with a `URLError`, reported at the route's line.
- `.json(_:)` throws ``StubEncodingFailed`` when its value doesn't encode, such as a `Double.nan`. At the top of a test it stops the test there. Inside a route's answer, the server fails the request with `URLError(.badServerResponse)` and reports it at that line.

A report names a request by its method, scheme, host and port. It shows each part of the path as `…` and only the names of the query items, so no credential the code sent reaches the test results. A route is named as your test wrote it, so don't put a real credential in a route's path. The recorded request's `url` keeps the whole address.

A held request the code under test cancels fails as cancelled at once, and doesn't keep the server alive.

### In an XCTest test

Before Swift 6.4, XCTest doesn't hear these reports, so a test passes when a request matched no route. Assert on what ``StubServer/verify()`` gives back, the list of problems the server found, which works on every Swift version:

```swift
import Testing
import UnderstudyHTTP
import XCTest

final class ForecastTests: XCTestCase {
    func testShowsTheForecast() async throws {
        let server = StubServer()
        let sunny = Forecast(city: "Cairo", degrees: 31)
        server.route(.get, "/forecast")
            .willReturn(try .json(sunny))
        let client = WeatherClient(session: server.session())

        let forecast = try await client.forecast(for: "Cairo")

        XCTAssertEqual(forecast, sunny)
        XCTAssertEqual(server.verify(), [])
    }
}
```

[Check that a mock was used](https://understudy.yousefmohamed.com/documentation/understudy/checkthatamockwasused/) says the same of a spy's `verify()`, and why the file imports `Testing`.

### When to stub the network

Stub the server to test the code that talks to `URLSession` itself. For code that depends on a client protocol, such as a repository or a screen, spy on that protocol with `@GenerateSpies` instead: the test is shorter, and doesn't change when an address does.

## See Also

- <doc:AnswerByWhatTheRequestHolds>
- <doc:TestATokenRefresh>
- ``StubServer``
- ``StubResponse``

<p align="center">
  <img src=".github/assets/social-preview.png" alt="Understudy: pure Swift test doubles that stand in for the real thing. A mask with a dashed second mask behind it.">
</p>

# Understudy

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/joeoct-oss/Understudy)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/joeoct-oss/Understudy)

**Mocks and fakes for your Swift tests, written for you.** Mark the functions and properties your fake stands in for, and Understudy's Swift macros record every call and answer the way your test says.

These stand-ins are called *test doubles*, as a stunt double stands in for an actor: a test uses one in place of a real dependency, such as a network client, a database or a clock, so the test decides what it answers and can check how it was called.

It has four tools, in three libraries, and a build plugin:

- **Spies** (`Understudy`): `@GenerateSpies` writes a test double for your protocol. Each function and property gets a spy that records its calls and gives scripted answers.
- **Test clock** (`Understudy`): `TestClock` moves only when your test moves it, so code that waits can be tested without real time passing.
- **Sample values** (`UnderstudySamples`): `@Sample` writes `sample(...)` for a struct, a class or an enum, so a test gets a complete value in one call, and `samples(_:)` for a list of structs or objects whose ids and names differ.
- **Network stubs** (`UnderstudyHTTP`): `StubServer` gives a test a real `URLSession` that talks to scripted routes, with no network. Each route is a spy, so a network layer and its refresh-token logic are tested with the same answers, held calls and expectations.
- **Spies for your own modules** (`GenerateSpiesPlugin`): a build plugin on a test target writes the spies `@GenerateSpies` would for protocols marked `// understudy:spy` in the modules it tests, in the test target only, so those modules never depend on Understudy. It runs in packages and in Xcode projects.

## Install

Understudy needs Swift 6.0 or later and runs on Apple platforms (iOS 16, macOS 13, tvOS 16, watchOS 9, visionOS 1) and Linux. Its one dependency is swift-syntax 602 or later, which SwiftPM picks for you.

Add the package, then add `Understudy` to your **test targets**. Your shipped code never depends on it.

```swift
dependencies: [
    .package(url: "https://github.com/joeoct-oss/Understudy", from: "1.6.0"),
],
targets: [
    .testTarget(
        name: "AppTests",
        dependencies: [
            "App",
            .product(name: "Understudy", package: "Understudy"),
        ]
    ),
]
```

### Building with xcodebuild

Understudy's spies come from Swift macros, and Xcode builds a package's macros only once someone trusts them. On your own Mac, Xcode asks once: choose **Trust & Enable**. A CI machine can't answer that prompt, so `xcodebuild` stops with "Macro ... must be enabled before it can be used". In CI, pass `-skipMacroValidation`:

```sh
xcodebuild test -scheme App -destination 'platform=iOS Simulator,name=iPhone 16' -skipMacroValidation
```

With Tuist, pass it after `--`: `tuist test -- -skipMacroValidation`. The flag trusts every macro in the build, not only Understudy's, without asking, so use it only for builds whose packages you trust. Your code is still compiled and tested as usual. `swift build` and `swift test` never ask, so SwiftPM and Linux builds need nothing.

`GenerateSpiesPlugin` is a package build plugin, which Xcode also builds only once someone trusts it. Xcode keeps the plugins you trusted in `plugins.json` in `~/Library/org.swift.swiftpm/security/`, each entry tied to the package's revision. For a CI build with Xcode, trust the plugin on a Mac and copy that file into the same folder on the CI machine before `xcodebuild` runs: CI then trusts exactly what you did, and a plugin another package brings, or an Understudy update, stops the build until you trust it and copy the file again. Don't pass `-skipPackagePluginValidation` for it: that flag trusts every package build plugin in the build, including ones a later dependency update adds, without any review.

To use `@Sample`, add `UnderstudySamples` to the target that declares your structs, classes and enums, even an app target. See [Documentation](#documentation).

## Quick start

Your app has a protocol:

```swift
protocol Catalog {
    func product(id productID: Int) -> Product?
}
```

In your test target, write a class that conforms to it. Put `@GenerateSpies` on the class and `@Spied` on each function, with no body:

```swift
import Testing
import Understudy

@GenerateSpies
final class SpyCatalog: Catalog {
    @Spied func product(id productID: Int) -> Product?
}

@Test
func showsTheProductItWasOpenedWith() {
    let catalog = SpyCatalog()
    catalog.productSpy.willReturn(.apple)

    let screen = ProductScreen(id: 7, catalog: catalog)

    let expectedIDs = [7]
    #expect(screen.title == "Apple")
    #expect(catalog.productSpy.calls == expectedIDs)
}
```

The macro writes the function's body and a spy named after it: `productSpy`. Because the class conforms to your protocol, the compiler keeps the double in step with the real thing.

### Protocols in your own modules

When the protocol lives in a module your app ships, such as a framework or a local package, mark it with a comment and let `GenerateSpiesPlugin` write its spy into the test target. The module never imports Understudy:

```swift
// understudy:spy
public protocol UserStorage: Sendable {
    func user(named name: String) async throws -> User?
}
```

A test target that runs the plugin then uses `UserStorageSpy()` like any other spy. [Generate spies for protocols in other modules](Sources/Understudy/Understudy.docc/Articles/GenerateSpiesForProtocolsInOtherModules.md) shows how to add the plugin in `Package.swift` and in Xcode, and [PluginSample](PluginSample) is an Xcode app that uses it.

[The documentation](#documentation) shows the rest: scripted answers, properties, async calls, strict mocks, the test clock and more.

## Network

To test the code that talks to `URLSession` itself, add `UnderstudyHTTP` to your test target, next to `Understudy`. It runs on every platform the package does, Linux included. Your network layer takes a `URLSession` (or a `URLSessionConfiguration`) instead of using `URLSession.shared`, and the test gives it the server's:

```swift
import Testing
import Understudy
import UnderstudyHTTP

@Test("A server error reaches the client as its own error")
func mapsAServerErrorToAppError() async {
    let server = StubServer()
    server.route(.get, "/me").willReturn(.status(503))
    let apiClient = APIClient(session: server.session())

    await #expect(throws: APIError.serviceUnavailable) {
        try await apiClient.currentUser()
    }
}
```

`server.route(.get, "/me")` is a `ThrowingSpy<RecordedRequest, StubResponse>`, so every spy feature works on it: `willReturn`, `willGiveNext`, `willThrow(URLError(.notConnectedToInternet))`, answers by condition with `willReturn(_:when:)`, `holdNextCall()`, `nextCall(within:)`, `calls`, `expect` and `.verifiesMocks`. A route matches a method, an exact path and, optionally, a host; anything finer, such as a header or a query item, is a `when:` condition. Each server's sessions reach only that server, so tests run in parallel with no `.serialized`. A request no route matches, or one a route has no answer for, fails with a `URLError` and fails the test at the line that made the server or the route. A report names the request by its method, scheme, host and port, with each part of the path shown as `…` and only the names of its query items, so no credential in a path or a query reaches the test results; `url` on the recorded request keeps the whole URL. A held request the code under test cancels fails as cancelled at once, and doesn't keep the server alive. `.json(_:)` throws `StubEncodingFailed` when its value doesn't encode, such as a `Double.nan`: at the top of a test it stops the test at that line, and inside a route's answer, such as `willAnswer { request in try .json(profile(for: request)) }`, the server fails the request with `URLError(.badServerResponse)`, unless the code under test already cancelled it, and either way fails the test at that line, so a broken stub is never mistaken for a scripted network failure.

To answer with what the server really sends, keep the response as a JSON file in the test target, add its folder to the target's resources, and serve it with `.fixture(named:in:)`. `Fixture.decode` in `Understudy` reads the same file in the model tests, so both read one copy; [Decode and serve recorded JSON](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy/decodeandserverecordedjson) has the rest.

```swift
// Package.swift
.testTarget(name: "AppTests", dependencies: [...], resources: [.copy("Fixtures")])

// AppTests
server.route(.get, "/me").willReturn(try .fixture(named: "profile", in: .module))
let profile = try Fixture.decode(User.self, named: "profile", in: .module)
```

A refresh-token race reads as the flow it tests: three requests get a 401, one refresh is held while they wait, and each retries with the new token.

```swift
@Test("Three requests that get a 401 share one refresh", .verifiesMocks)
func refreshesOnceWhenThreeRequestsGet401() async throws {
    let server = StubServer()
    // the app's own TokenStore, from @GenerateSpies
    let tokenStore = TokenStoreSpy()
    let apiClient = APIClient(session: server.session(), tokenStore: tokenStore)

    let profileRoute = server.route(.get, "/me")
    profileRoute.willReturn(.unauthorized(.invalidToken), when: { request in request.bearerToken == "old" })
    profileRoute.willReturn(try .json(User(name: "Ana")), when: { request in request.bearerToken == "new" })
    let tokenRoute = server.route(.post, "/oauth/token")
    let heldRefresh = tokenRoute.holdNextCall()

    async let firstProfile = apiClient.currentUser()
    async let secondProfile = apiClient.currentUser()
    async let thirdProfile = apiClient.currentUser()

    // the refresh is in flight
    let refreshRequest = await heldRefresh.arrived()
    // the three 401s are in
    for _ in 1...3 {
        _ = await profileRoute.nextCall(within: 1)
    }
    heldRefresh.resume(returning: .oauthToken(access: "new", refresh: "second", expiresIn: 3600))

    _ = try await [firstProfile, secondProfile, thirdProfile]
    #expect(refreshRequest?.oauthTokenRequest?.grant == .refreshToken("first"))
    tokenRoute.expect(times: 1)
    profileRoute.expect(times: 3, where: { request in request.bearerToken == "new" })
    tokenStore.saveSpy.expect(Tokens(access: "new", refresh: "second"))
}
```

The auth helpers follow the standards, so a test reads the intent, not the wire format. A `RecordedRequest` gives `authorization` (`.bearer`, `.basic(user:password:)` or `.other`, in any case), `bearerToken`, `basicCredentials`, `header(_:)` in any case, `cookies`, `formBody`, `decodedBody(as:)`, and `oauthTokenRequest`, which reads a token endpoint call's grant (refresh token, authorization code with its PKCE verifier, client credentials or password), scope and client, from a Basic header or the body. A `StubResponse` answers with `.status(_:)`, `.json(_:)`, `.data(_:)`, `.oauthToken(access:refresh:expiresIn:scope:)`, `.oauthError(.invalidGrant)` and `.unauthorized(.invalidToken)`, with the status codes and headers RFC 6749 and RFC 6750 give them, and `.delayed(by:)` waits on the server's clock: `StubServer(clock: TestClock())` tests retry delays and timeouts without waiting, since each request times out on that clock too, after its own `timeoutInterval` or the session's, as a real session does, and `.paced(every:)` waits on it before each part of a body. `try TestJWT.unsigned(expiresAt:claims:)` gives an unsigned token for code that reads `exp` to refresh early, and throws `StubEncodingFailed` for a claim that doesn't encode; it lives in this test product, so it never ships in an app.

A `when:` condition can pick an answer by the body the code sent. For a JSON body, `jsonField(_:)` reads one value by its path, such as `"user.name"` or `"items.0.id"`, and `hasJSONBody(containing:)` checks several fields at once, whatever else the body holds, so no test declares a `Decodable` type just to read a field. Values compare with Swift literals, and a number keeps the text it was sent with, so an id above 2^53 keeps every digit. For a form body, `formValue(_:)` reads a field the same way. `hasJSONBody(equalTo:)` compares the whole body with a value's JSON, whatever its key order, and throws `StubEncodingFailed` when the value doesn't encode, so it goes in `willAnswer`, since a `when:` condition can't throw.

```swift
let loginRoute = server.route(.post, "/login")
loginRoute.willReturn(try .json(["token": "good"]), when: { request in
    request.hasJSONBody(containing: ["username": "ada", "remember": true])
})
loginRoute.willReturn(.status(401), when: { request in request.jsonField("username") == "mallory" })
let tokenRoute = server.route(.post, "/token")
tokenRoute.willReturn(.status(400), when: { request in request.formValue("grant_type") != "refresh_token" })
```

On Linux the body of `URLSession.upload(for:from:)` never reaches the stub, so it records as empty there: a condition reads no field from it, so one that asks for a field's value is false, while one that asks for a value to differ, such as `formValue("grant_type") != "refresh_token"`, is true. Send the body in the request's `httpBody` with `data(for:)` to test it on every platform.

Code that reads a body as it arrives, such as server-sent events, a list of JSON lines or a download's progress, is tested with the parts it reads. `.parts(_:)`, `.lines(_:)` and `.serverSentEvents(_:)` script the parts up front, and `.failing(with: URLError(.networkConnectionLost))` drops the connection after them. To check what the code does after each part, answer with a `StubBodyStream` and send the parts from the test. Each `send` returns once the session has the part, not once the code under test has read it, so the test waits for the reaction it checks, here the next price the ticker publishes.

```swift
@Test("Shows each price as it arrives")
func showsEachPriceAsItArrives() async throws {
    let server = StubServer()
    let priceStream = StubBodyStream()
    server.route(.get, "/prices").willReturn(.stream(priceStream))
    let ticker = PriceTicker(session: server.session())

    var shownPrices = ticker.prices.makeAsyncIterator()

    let watching = Task { await ticker.watch() }
    try await priceStream.send(line: #"{"price": 10}"#)
    #expect(await shownPrices.next() == 10)

    priceStream.fail(with: URLError(.networkConnectionLost))
    await watching.value
    #expect(await ticker.state == .reconnecting)
}
```

A route answers a download task, from `download(for:)`, `download(from:)`, a completion handler or a download delegate, as it answers `data(for:)`: the request is recorded and matched by its method and path, and the answer's body becomes the downloaded file, on Apple platforms and Linux alike. A body in parts reaches a download delegate as `didWriteData` progress, with the total from the `Content-Length` the server adds to every answer whose body it knows up front, so a progress bar's test sees the download advance to its total. Apple reports progress periodically, so one step can hold more than one part. Move the file before the completion returns, as `URLSession` already asks.

```swift
@Test("Saves the downloaded report")
func savesTheDownloadedReport() async throws {
    let server = StubServer()
    let reportBytes = Data("quarterly report".utf8)
    server.route(.get, "/reports/q3.pdf")
        .willReturn(.data(reportBytes, headers: ["Content-Type": "application/pdf"]))
    let downloader = ReportDownloader(session: server.session(), folder: temporaryFolder)

    let savedFile = try await downloader.download(quarter: 3)

    #expect(try Data(contentsOf: savedFile) == reportBytes)
}
```

`finish()` ends the body. A send waits up to a second for a request to take its part, as `nextCall(within:)` waits for a call, and throws `StubPartNotSent` when none does or the body already ended; once the code under test cancels its request, a send throws `CancellationError`. One stream answers one request.

A route answers with a redirect the session follows with `.redirect(to:status:)`, such as `.redirect(to: "/v2/profile", status: 308)`, so code that relies on a moved resource, or on its delegate refusing a redirect, is tested: the new request goes to the route that matches it on the same server and is recorded there, with the method and body a real session sends, and a delegate's `willPerformHTTPRedirection` decides first. A plain `.status(302)` with a `Location` header is still handed to the code under test as it is.

What differs by platform: on Linux, the body of `URLSession.upload(for:from:)` never reaches the stub, so it records as empty there, and headers set in `httpAdditionalHeaders` aren't recorded; on Apple platforms both are. A 3xx is served as a plain response on both unless it is a `.redirect(to:status:)`. On Apple platforms the session follows that, unless a delegate has the `willPerformHTTPRedirection` method; then, and always on Linux, where Foundation stops the process when a stub asks it to follow one, the stub asks the delegate and follows the redirect as Linux's own loader would, so the task's `currentRequest` keeps the first request and a loop stops after 20 redirects with `URLError(.httpTooManyRedirects)`. On Linux the delegate given to an async call such as `data(for:delegate:)` isn't asked, as Linux's own loader doesn't ask it for a real server either. A body in parts reaches a data delegate in order on both, though the loading system can hand it two parts sent together in one piece. `bytes(for:)` reads it part by part only on Apple platforms, since Linux has no `bytes(for:)`; `data(for:)` and a completion handler get the parts joined on both, a stream keeping them on Linux until it ends. On Apple platforms a part sent right before `failing(with:)` or `fail(with:)` can be dropped, so the reader may get only the error, and each answer in parts carries `X-Content-Type-Options: nosniff` unless the test sets that header itself, since Apple's loading system otherwise holds a `text/plain` body until it ends. On Linux, suspending a task stops its stream as a cancel does. On Linux, Foundation gives a download served by a stub no file of its own, so the stub writes the body to a temporary file and records it where Foundation looks for a finished download's file, a property Foundation keeps internal. If a later Foundation moves that property, a download that would end normally fails with `URLError(.cannotCreateFile)` and fails the test at the route's line, saying why. As with Linux's own downloads, Foundation leaves that file in place once a completion handler or `didFinishDownloadingTo` returns, so move or remove it there. Progress follows each platform's own loader: on Linux, the delegate given to `download(for:delegate:)` gets `didWriteData` for each part, while on Apple platforms it gets none, and on both a completion handler alone gets none.

For a repository that depends on a client protocol rather than on `URLSession`, spy on that protocol with `@GenerateSpies` instead. A generic `send<Response: Decodable>(_:)` is recorded the same way as any generic function; see *Double generic functions and actors* in the documentation.

## Documentation

The documentation for every product is on the Swift Package Index, built from the DocC docs in this repository:

- **[Understudy](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy)**: a tutorial, *Write your first test double*; guides for scripting answers by argument, testing code that waits, testing retries and timeouts, checking calls across doubles, static spies in parallel tests, strict mocks, ranges of calls, and protocols that declare an `init`; articles on everything a double can stand in for and what the macros refuse; and the API reference.
- **[UnderstudySamples](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudysamples)**: `@Sample`, its defaults and its limits.
- **[UnderstudyHTTP](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudyhttp)**: the stub server and its routes, the requests it records, the responses it answers and the auth helpers, each in the API reference of its type; the [Network](#network) section above shows them at work.

Those links open the latest release. The [documentation for main](https://swiftpackageindex.com/joeoct-oss/Understudy/main/documentation/understudy) can also describe changes not yet released (see the [CHANGELOG](CHANGELOG.md)). Every example in the tutorial, the guides and the articles is compiled and run by the tests in `Tests/UnderstudyTests/Guides/`.

## What 1.x promises

From 1.0.0 on, versions follow [Semantic Versioning](https://semver.org/):

- **Your tests keep compiling.** Every 1.x version keeps the public API of 1.0.0: nothing public is removed or renamed, no signature, argument label or default changes, and no protocol gains a requirement you'd have to write. [CI](.github/workflows/ci.yml) compares the `Understudy` library's public API with the latest release and fails a change that breaks this; when it runs is in the [Checks](.github/workflows/checks.yml) workflow's header.
- **The code the macros write can improve in a minor version,** as long as code that uses the double still compiles: an initializer argument can gain a default, and a requirement the macros refused can become one they write. Their error messages and fix-its can be reworded.
- **The same toolchains keep working:** Swift 6.0 or later, in Swift 5 or Swift 6 language mode, and swift-syntax 602 or later. The swift-syntax range only grows.
- **The same platforms keep working:** the ones under [Install](#install). The one exception is 1.3.0, which raised them from iOS 13, macOS 10.15, tvOS 13 and watchOS 6 to the versions `TestClock` and `UnderstudyHTTP` already needed; a project that deploys below them stays on 1.2.
- **The exceptions to "your tests keep compiling" are 1.3.0's `UnderstudyHTTP`, two narrow `@Sample` cases in 1.4.0 and two narrow typed `throws` cases in 1.6.0.** In 1.3.0, a stub helper that can fail now throws instead of recording an issue and answering a made-up value: `StubResponse.json(_:)` and `TestJWT.unsigned(expiresAt:claims:)` need `try`. The compiler points to each call: add `try`, and `throws` to a test that doesn't throw yet. In 1.4.0, `@Sample` also writes `static func samples(_ count: Int) -> [Self]`, so a struct with `@Sample` that already declares `samples(_ count: Int)` gets a redeclaration error: rename that member (an overload with another parameter type, such as `samples(_ value: String)`, still compiles). And a struct with `@Sample` that declares its own `init` now gets a `sample(...)` that calls that `init`, where it used to call the memberwise one: with several `init`s, whatever their labels, mark the one to call with `@SampleInit` (an `init` inside `#if` can't be marked, so declare the one to call outside `#if`), and a parameter whose type has no `sample()` of its own needs a default in the `init`, since a property's initial value is no longer used ([1.4.0 notes](CHANGELOG.md#140---2026-12-06)). In 1.6.0, a spy of a requirement written `throws(Swift.Never)` is a plain `Spy`, as one written `throws(Never)` always was, so a test that scripted an error on it with `willThrow` no longer compiles: drop that line, since the requirement can't throw. And `@GenerateSpies` refuses a typed `throws` of a type that names `understudyCaughtError`, a name its spy uses: rename that type ([1.6.0 notes](CHANGELOG.md#160---2026-12-19)).
- **Bug fixes come in patch versions.** A change in behaviour your tests could notice, other than a fix, waits for a minor version and is listed in the [CHANGELOG](CHANGELOG.md).

A change that would break any of this waits for 2.0.0.

## License

MIT. See [LICENSE](LICENSE).

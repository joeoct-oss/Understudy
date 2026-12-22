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

To test the code that talks to `URLSession` itself, add `UnderstudyHTTP` to your test target, next to `Understudy`. Your network layer takes a `URLSession` (or a `URLSessionConfiguration`) instead of using `URLSession.shared`, and the test gives it the server's:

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

Each route is a spy, so scripted answers, held calls and expectations all work on requests. The guides show the rest:

- [Stub your first request](https://understudy.yousefmohamed.com/documentation/understudyhttp/stubyourfirstrequest/): the client, the answers, the failures, and how a route is matched.
- [Answer by what the request holds](https://understudy.yousefmohamed.com/documentation/understudyhttp/answerbywhattherequestholds/): a header, a JSON body or a form.
- [Test a token refresh](https://understudy.yousefmohamed.com/documentation/understudyhttp/testatokenrefresh/): three requests that share one refresh, and the OAuth 2 helpers.
- [Test a body that arrives in parts](https://understudy.yousefmohamed.com/documentation/understudyhttp/testabodythatarrivesinparts/): server-sent events and live feeds, one part at a time.
- [Test a download](https://understudy.yousefmohamed.com/documentation/understudyhttp/testadownload/) and [follow a redirect](https://understudy.yousefmohamed.com/documentation/understudyhttp/followaredirect/).
- [What differs by platform](https://understudy.yousefmohamed.com/documentation/understudyhttp/whatdiffersbyplatform/): for tests that also run on Linux.

## Documentation

The documentation for every product is on the Swift Package Index, built from the DocC docs in this repository:

- **[Understudy](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy)**: a tutorial, *Write your first test double*; guides for scripting answers by argument, testing code that waits, testing retries and timeouts, checking calls across doubles, static spies in parallel tests, strict mocks, ranges of calls, and protocols that declare an `init`; articles on everything a double can stand in for and what the macros refuse; and the API reference.
- **[UnderstudySamples](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudysamples)**: `@Sample`, its defaults and its limits.
- **[UnderstudyHTTP](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudyhttp)**: the guides the [Network](#network) section lists, and the API reference of the stub server, its requests, its responses and the auth helpers.

Those links open the latest release. The [documentation for main](https://swiftpackageindex.com/joeoct-oss/Understudy/main/documentation/understudy) can also describe changes not yet released (see the [CHANGELOG](CHANGELOG.md)). Every example in the tutorial, the guides and the articles is compiled and run by the tests in this repository.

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

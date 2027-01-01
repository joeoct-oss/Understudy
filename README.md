<p align="center">
  <a href="https://understudy.yousefmohamed.com"><img src=".github/assets/readme-banner.svg" alt="Understudy: plays the part, remembers every line. Mocks and fakes for your Swift tests, written for you."></a>
</p>

# Understudy

<p align="center">
  <a href="https://understudy.yousefmohamed.com/documentation/">Documentation</a> ·
  <a href="https://understudy.yousefmohamed.com/tutorials/understudy/">Tutorials</a> ·
  <a href="https://understudy.yousefmohamed.com/examples/">Examples</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/joeoct-oss/Understudy)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/joeoct-oss/Understudy)

A test often needs a stand-in for a real dependency, such as a network client, a database or a clock. Understudy writes that stand-in, called a *test double*: mark what it stands in for, and Swift macros write the code that records every call and answers the way your test says.

<p align="center">
  <img src=".github/assets/how-it-works.svg" alt="Your code calls the double as it would call the real catalog. Your test scripts the double's answer, then checks what your code shows and which calls the double got.">
</p>

## See it work

Your app has a protocol, and a screen that uses it:

```swift
protocol Catalog {
    func product(id productID: Int) -> Product?
}
```

In your test target, write a class that conforms to the protocol, and leave the body out:

```swift
import Testing
import Understudy

@GenerateSpies
final class SpyCatalog: Catalog {
    @Spied func product(id productID: Int) -> Product?
}

@Test("The screen shows the product it was opened with")
func showsTheProductItWasOpenedWith() {
    let catalog = SpyCatalog()
    catalog.productSpy.willReturn(.apple)

    let screen = ProductScreen(id: 7, catalog: catalog)

    let expectedIDs = [7]
    #expect(screen.title == "Apple")
    #expect(catalog.productSpy.calls == expectedIDs)
}
```

The macro writes the function's body and a spy named after it, `productSpy`. Because the class conforms to your protocol, the compiler keeps the double in step with the real thing.

**[Write your first double in ten minutes →](https://understudy.yousefmohamed.com/tutorials/understudy/)**

### Protocols in your own modules

When the protocol lives in a module your app ships, such as a framework or a local package, mark it with a comment and let `GenerateSpiesPlugin` write its spy into the test target. The module never imports Understudy:

<!-- not compiled: the spy plugin reads it; PluginFixtures/SameAndLocalPackages builds this protocol -->
```swift
// understudy:spy
public protocol UserStorage: Sendable {
    func user(named name: String) async throws -> User?
}
```

A test target that runs the plugin then uses `UserStorageSpy()` like any other spy. [Generate spies for protocols in other modules](https://understudy.yousefmohamed.com/documentation/understudy/generatespiesforprotocolsinothermodules/) shows how to add the plugin in `Package.swift` and in Xcode, and [PluginSample](PluginSample) is an Xcode app that uses it.

## What is inside

| Tool | What it does | Product |
|---|---|---|
| [Spies](https://understudy.yousefmohamed.com/documentation/understudy/scriptaspyandreaditscalls/) | A double for your protocol from one macro: functions, properties, subscripts, async and throwing calls, generics, actors, an `init`, and streams the test feeds. It answers by argument, and checks how often and in which order calls came | `Understudy` |
| [Spies over a working fake](https://understudy.yousefmohamed.com/documentation/understudy/spyonaworkingfake/) | Records every call and passes it on to your in-memory fake, unless the test scripts an answer | `Understudy` |
| [Test clock](https://understudy.yousefmohamed.com/documentation/understudy/testcodethatwaits/) | Time that moves only when your test moves it, so a delay, a retry or a request's timeout takes no real time | `Understudy` |
| [Network stubs](https://understudy.yousefmohamed.com/documentation/understudyhttp/stubyourfirstrequest/) | A real `URLSession` that talks to scripted routes, with no network: JSON, recorded files, bodies in parts, downloads, redirects and token refreshes | `UnderstudyHTTP` |
| [Sample values](https://understudy.yousefmohamed.com/documentation/understudysamples/) | `@Sample` gives a struct, a class or an enum a complete value in one call, and a struct or a class a list of them | `UnderstudySamples` |
| [Spies for your own modules](https://understudy.yousefmohamed.com/documentation/understudy/generatespiesforprotocolsinothermodules/) | A build plugin writes spies in the test target only, so your modules never depend on Understudy | `GenerateSpiesPlugin` |

## Install

Understudy needs Swift 6.2 or later, which Xcode 26 has, and runs on iOS 16, macOS 13, tvOS 16, watchOS 9, visionOS 1 and Linux. Every library also builds for Android, and `Understudy` and `UnderstudySamples` build for Wasm.

`GenerateSpiesPlugin` runs on the machine that builds the tests, macOS or Linux. CI runs it from Swift 6.2 in a package, and in an Xcode project from Xcode 26.0.1 for a macOS app's tests and from Xcode 26.6 for an iOS app's.

Add the package, then add `Understudy` to your **test target**. Your shipped code never depends on it.

<!-- not compiled: a package manifest -->
```swift
platforms: [.iOS(.v16), .macOS(.v13)],
dependencies: [
    .package(url: "https://github.com/joeoct-oss/Understudy", from: "1.7.0"),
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

The first time Xcode builds the tests, it asks you to trust the macros: choose **Trust & Enable**. For `xcodebuild` on a CI machine, Tuist and the other products, see [Set up Understudy](https://understudy.yousefmohamed.com/documentation/understudy/setupunderstudy/).

## Documentation

[The website](https://understudy.yousefmohamed.com) has the tutorials, the examples and the docs of each library:

- [Understudy](https://understudy.yousefmohamed.com/documentation/understudy/): spies, mocks, working fakes, the test clock, JSON fixtures and the spy plugin
- [UnderstudyHTTP](https://understudy.yousefmohamed.com/documentation/understudyhttp/): the stub server, its answers and the requests it records
- [UnderstudySamples](https://understudy.yousefmohamed.com/documentation/understudysamples/): `@Sample` and its marks

### Find what you need

| I want to | Read |
|---|---|
| Learn it step by step | [Tutorials](https://understudy.yousefmohamed.com/tutorials/understudy/) |
| Copy a whole test that works | [Examples](https://understudy.yousefmohamed.com/examples/) |
| Answer differently for each argument | [Script answers by argument](https://understudy.yousefmohamed.com/documentation/understudy/scriptanswersbyargument/) |
| Fail the test when a call is missing or extra | [Check that a mock was used](https://understudy.yousefmohamed.com/documentation/understudy/checkthatamockwasused/) |
| Fail an XCTest test on the same problems | [Use Understudy in XCTest tests](https://understudy.yousefmohamed.com/documentation/understudy/useunderstudyinxctesttests/) |
| Check the order of calls on several doubles | [Check calls across doubles](https://understudy.yousefmohamed.com/documentation/understudy/checkcallsacrossdoubles/) |
| Check what a screen shows while a call is in flight | [Test code that waits](https://understudy.yousefmohamed.com/documentation/understudy/testcodethatwaits/) |
| Feed an `AsyncStream` one value at a time | [Feed a stream to the code under test](https://understudy.yousefmohamed.com/documentation/understudy/feedastreamtothecodeundertest/) |
| Test retries, backoff and timeouts | [Test retries and timeouts](https://understudy.yousefmohamed.com/documentation/understudy/testretriesandtimeouts/) |
| Test an API client and its token refresh | [Stub your first request](https://understudy.yousefmohamed.com/documentation/understudyhttp/stubyourfirstrequest/), then [Test a token refresh](https://understudy.yousefmohamed.com/documentation/understudyhttp/testatokenrefresh/) |
| Test server-sent events, a live feed or a download | [Test a body that arrives in parts](https://understudy.yousefmohamed.com/documentation/understudyhttp/testabodythatarrivesinparts/), [Test a download](https://understudy.yousefmohamed.com/documentation/understudyhttp/testadownload/) |
| Read recorded JSON in tests | [Decode and serve recorded JSON](https://understudy.yousefmohamed.com/documentation/understudy/decodeandserverecordedjson/) |
| Know why the macro refuses my protocol | [What the macros refuse](https://understudy.yousefmohamed.com/documentation/understudy/whatthemacrosrefuse/) |

The website describes the `main` branch, which can be ahead of the latest release: what isn't released yet is in the entry files in [`changelog/`](changelog/README.md) and under Unreleased in the [CHANGELOG](CHANGELOG.md). The tests in this repository compile and run every example here, in the guides and in the tutorials ([`check-doc-examples.py`](scripts/check-doc-examples.py) holds the rule), apart from package manifests and the code the build plugin reads or writes.

## What 2.x promises

Versions follow [Semantic Versioning](https://semver.org/). Through every 2.x version your tests keep compiling, and the same toolchains and platforms keep working. [What 2.x promises](https://understudy.yousefmohamed.com/documentation/understudy/whatversiontwopromises/) says exactly what that covers. Coming from 1.x? [Move from 1.x to 2.0](https://understudy.yousefmohamed.com/documentation/understudy/movefromversionone/) has each change, with the code before and after.

## License

MIT. See [LICENSE](LICENSE).

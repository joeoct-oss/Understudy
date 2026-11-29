<p align="center">
  <img src=".github/assets/social-preview.png" alt="Understudy: pure Swift test doubles that stand in for the real thing. A mask with a dashed second mask behind it.">
</p>

# Understudy

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/joeoct-oss/Understudy)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/joeoct-oss/Understudy)

**Mocks and fakes for your Swift tests, written for you.** Mark the functions and properties your fake stands in for, and Understudy's Swift macros record every call and answer the way your test says.

These stand-ins are called *test doubles*, as a stunt double stands in for an actor: a test uses one in place of a real dependency, such as a network client, a database or a clock, so the test decides what it answers and can check how it was called.

It has three tools, in two products:

- **Spies** (`Understudy`): `@GenerateSpies` writes a test double for your protocol. Each function and property gets a spy that records its calls and gives scripted answers.
- **Test clock** (`Understudy`): `TestClock` moves only when your test moves it, so code that waits can be tested without real time passing.
- **Sample values** (`UnderstudySamples`): `@Sample` writes `sample(...)` for a struct, so a test gets a complete value in one call.

## Install

Understudy needs Swift 6.0 or later and runs on Apple platforms (iOS 13, macOS 10.15, tvOS 13, watchOS 6, visionOS 1) and Linux. Its one dependency is swift-syntax 602 or later, which SwiftPM picks for you.

Add the package, then add `Understudy` to your **test targets**. Your shipped code never depends on it.

```swift
dependencies: [
    .package(url: "https://github.com/joeoct-oss/Understudy", from: "1.0.1"),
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

To use `@Sample`, add `UnderstudySamples` to the target that declares your structs, even an app target. See [Documentation](#documentation).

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

[The documentation](#documentation) shows the rest: scripted answers, properties, async calls, strict mocks, the test clock and more.

## Documentation

The documentation for both products is on the Swift Package Index, built from the DocC docs in this repository:

- **[Understudy](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy)**: a tutorial, *Write your first test double*; guides for scripting answers by argument, testing code that waits, checking calls across doubles, static spies in parallel tests, strict mocks, ranges of calls, and protocols that declare an `init`; articles on everything a double can stand in for and what the macros refuse; and the API reference.
- **[UnderstudySamples](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudysamples)**: `@Sample`, its defaults and its limits.

Those links show the latest release, 1.0.1. The tutorial, the guides, the articles and the fuller `@Sample` page are new on main and come with the next release; until then they are in the [documentation for main](https://swiftpackageindex.com/joeoct-oss/Understudy/main/documentation/understudy), which can also describe changes not yet released (see the [CHANGELOG](CHANGELOG.md)). Every example in them is compiled and run by the tests in `Tests/UnderstudyTests/Guides/`.

## What 1.x promises

From 1.0.0 on, versions follow [Semantic Versioning](https://semver.org/):

- **Your tests keep compiling.** Every 1.x version keeps the public API of 1.0.0: nothing public is removed or renamed, no signature, argument label or default changes, and no protocol gains a requirement you'd have to write. [CI](.github/workflows/ci.yml) compares the `Understudy` library's public API with the latest release on every change to the package's code, on the pull request and in the merge queue (which changes count is in [`scripts/ci-legs.py`](scripts/ci-legs.py)), and fails one that breaks this.
- **The code the macros write can improve in a minor version,** as long as code that uses the double still compiles: an initializer argument can gain a default, and a requirement the macros refused can become one they write. Their error messages and fix-its can be reworded.
- **The same toolchains keep working:** Swift 6.0 or later, in Swift 5 or Swift 6 language mode, and swift-syntax 602 or later. The swift-syntax range only grows.
- **The same platforms keep working:** the ones under [Install](#install).
- **Bug fixes come in patch versions.** A change in behaviour your tests could notice, other than a fix, waits for a minor version and is listed in the [CHANGELOG](CHANGELOG.md).

A change that would break any of this waits for 2.0.0.

## License

MIT. See [LICENSE](LICENSE).

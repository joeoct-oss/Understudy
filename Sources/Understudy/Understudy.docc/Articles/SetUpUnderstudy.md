# Set up Understudy

Add the package to the right targets, let Xcode and CI build its macros, and check that a first test runs.

## Overview

Understudy needs Swift 6.2 or later, which Xcode 26 has. It runs on iOS 16, macOS 13, tvOS 16, watchOS 9, visionOS 1 and Linux. Its one dependency is swift-syntax 602 or later, which SwiftPM picks for you.

It also builds for two platforms where its own tests don't run yet:

| Platform | Libraries | Swift SDK |
|---|---|---|
| Android, API level 28 or later | `Understudy`, `UnderstudySamples` and `UnderstudyHTTP` | 6.3 or later |
| Wasm | `Understudy` and `UnderstudySamples` | 6.2 or later |

`UnderstudyHTTP` isn't available on Wasm, whose Foundation has no `URLSession`. A test target that also builds for Wasm leaves it out there with a condition on the dependency, such as `condition: .when(platforms: [.macOS, .linux])`, and puts the code that uses it under `#if canImport(UnderstudyHTTP)`.

`GenerateSpiesPlugin` runs on the machine that builds the tests, not on the platform they are for. CI runs it in each of these:

| Tests | Builds on | Lowest version CI runs |
|---|---|---|
| Of a package | macOS and Linux | Swift 6.2, which Xcode 26.0.1 has |
| Of a macOS app, in an Xcode project | macOS | Xcode 26.0.1 |
| Of an iOS app, in an Xcode project | macOS | Xcode 26.6 |

### Choose the products

| You want to | Add | To |
|---|---|---|
| Write spies, or move time with a test clock | `Understudy` | Your test target |
| Stub the network | `UnderstudyHTTP`, next to `Understudy` | Your test target |
| Make sample values with `@Sample` | `UnderstudySamples` | The target that declares the types, even an app |
| Write spies for protocols in your own modules | `GenerateSpiesPlugin` in `plugins`, and `Understudy` in `dependencies` | Your test target |

Your shipped code never depends on `Understudy`. What `UnderstudySamples` writes sits inside `#if DEBUG`, so a release build carries none of it.

### In a package

Add the package and its products in `Package.swift`. List your platforms too: a package that names no macOS version gets an old one by default, and SwiftPM then refuses to build it with Understudy on a Mac.

<!-- not compiled: a package manifest -->
```swift
platforms: [.iOS(.v16), .macOS(.v13)],
dependencies: [
    .package(
        url: "https://github.com/joeoct-oss/Understudy",
        from: "1.7.0"
    )
],
targets: [
    .target(name: "App"),
    .testTarget(
        name: "AppTests",
        dependencies: [
            "App",
            .product(name: "Understudy", package: "Understudy"),
        ]
    ),
]
```

### In an Xcode project

1. Choose File, Add Package Dependencies, and enter `https://github.com/joeoct-oss/Understudy`.
2. Set the target of `Understudy` to your **test target**, not the app.
3. Build the tests. Xcode asks once to trust Understudy's macros: choose **Trust & Enable**.

To run `GenerateSpiesPlugin` in a project, see <doc:GenerateSpiesForProtocolsInOtherModules>.

### On a CI machine

`swift build` and `swift test` never ask for trust, so SwiftPM and Linux builds need nothing.

`xcodebuild` can't answer the prompt. It stops with "Macro ... must be enabled before it can be used", so pass `-skipMacroValidation`:

```sh
xcodebuild test -scheme App -destination 'platform=iOS Simulator,name=iPhone 16' -skipMacroValidation
```

With Tuist, pass it after `--`: `tuist test -- -skipMacroValidation`.

> Important: The flag trusts every macro in the build, not only Understudy's, so use it only for builds whose packages you trust. Your code is still compiled and tested as usual.

The build plugin has a prompt of its own. <doc:GenerateSpiesForProtocolsInOtherModules#Trusting-the-plugin-in-Xcode> shows how to trust exactly that plugin on a CI machine.

### With XCTest

Understudy works in Swift Testing and in XCTest tests, and a target can hold both. In an XCTest file, import `Testing` next to `XCTest` and `Understudy`. Before Swift 6.4, `verify()` alone doesn't fail an XCTest test: write `XCTAssertEqual(payments.chargeSpy.verify(), [])` instead, as <doc:CheckThatAMockWasUsed#In-an-XCTest-test> shows.

### Check that it works

Follow the tutorials, <doc:/tutorials/Understudy>. The first one writes a double and its tests in about ten minutes.

## See Also

- <doc:WhatVersionOnePromises>
- <doc:GenerateSpiesForProtocolsInOtherModules>

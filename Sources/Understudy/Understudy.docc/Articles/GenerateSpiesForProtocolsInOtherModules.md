# Generate spies for protocols in other modules

Get a spy for a protocol in your app's own modules, while those modules never depend on Understudy.

## Overview

``GenerateSpies()`` on a protocol writes its spy next to it, so the protocol's module imports Understudy and ships the spy. For a protocol in a module your app ships, such as a `Domain` package, mark the protocol with a comment instead, and let the spy plugin write its spy into your test target:

<!-- not compiled: the spy plugin writes this spy; PluginFixtures/SameAndLocalPackages builds it -->
```swift
// understudy:spy
public protocol UserStorage: Sendable {
    func user(named name: String) async throws -> User?
    func save(_ user: User) async throws
}
```

The module needs no import and no dependency. The comment does nothing until a test target runs the plugin.

### Run the plugin on your test target

In `Package.swift`, add `GenerateSpiesPlugin` to the test target's plugins. The test target depends on the `Understudy` product, as for any test that uses a spy:

<!-- not compiled: a package manifest -->
```swift
.testTarget(
    name: "DomainTests",
    dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
    plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
)
```

A test target that runs the plugin without depending on `Understudy` stops the build with one message from the plugin that says what to add.

### Use the spy

The spy simply exists, named with `Spy` added, with the same API ``GenerateSpies()`` gives:

<!-- not compiled: the spy plugin writes UserStorageSpy; PluginFixtures/SameAndLocalPackages builds it -->
```swift
@Test func greetsAStoredUser() async throws {
    let storage = UserStorageSpy()
    storage.userSpy.willReturn(User(name: "Hassan"))

    let greeting = try await Greeter(storage: storage).greeting(for: "Hassan")

    #expect(greeting == "Hello, Hassan")
    #expect(storage.userSpy.callCount == 1)
}
```

The build writes the spies again whenever a module they come from changes, so a spy never goes stale and there is no file to commit. A build with no change runs nothing, and an edit to one module writes only that module's spies again.

### Which modules the plugin reads

The plugin reads the modules the test target depends on directly, from the same package or from a local package (one added with `.package(path:)`). It never reads a remote package, whatever its name, so a dependency's protocols get no spies from your test target.

Each module's spies belong in one target. When several test targets need them, run the plugin on a test-support target and import that target from each test target: a public protocol's spy is public.

<!-- not compiled: a package manifest -->
```swift
.target(
    name: "TestSupport",
    dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
    plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
),
.testTarget(name: "CheckoutTests", dependencies: ["Domain", "TestSupport"]),
.testTarget(name: "ReceiptTests", dependencies: ["Domain", "TestSupport"]),
```

### The marker

The marker is the line `// understudy:spy`, exactly, right above the protocol or above its attributes, with no blank line between. A doc comment may come before it.

- A line that looks like the marker but isn't, such as `// Understudy: spy`, is a warning at that line, and the protocol gets no spy.
- The marker above anything that isn't a protocol is a warning at that line.
- A protocol with ``GenerateSpies()`` and the marker gets one spy, from the macro, and a remark.

### What the spies look like

Each protocol gets the spy ``GenerateSpies()`` writes for it, so every rule under <doc:ScriptASpyAndReadItsCalls>, <doc:DoublePropertiesAndSubscripts> and <doc:DoubleGenericFunctionsAndActors> holds. On top of that:

- **Public and internal protocols.** A public protocol's spy goes in a file that imports its module plainly, and builds in any configuration. An internal protocol's spy goes in a file with `@testable import`, so it builds wherever a `@testable` test does.
- **Conditions.** A protocol inside `#if os(macOS)` gets its spy inside the same `#if`, so the test target still builds on other platforms. The imports of the protocol's file are copied too, with their attributes and conditions.
- **Isolation.** Built with Swift 6.2 or later, the spies are `nonisolated`, so they conform to your nonisolated protocols even in a test target whose code is isolated to the main actor by default. A protocol with a global actor, such as `@MainActor`, keeps it on its spy instead.
- **Parents.** A marked protocol that inherits another marked one gets the forwarding spy ``GenerateSpies()`` writes, from any module the test target reads. A parent that isn't marked is an error at the child's line that names the parent to mark.
- **A spy you already have.** When the test target already declares a type with the spy's name, such as a `UserStorageSpy` written by hand, the plugin writes none and says so in a remark. Delete yours to use the written one.

### Errors

Each error points at the protocol's own line, so Xcode and `swift build` show it there, and the build stops before the spies compile.

- Whatever ``GenerateSpies()`` refuses on a protocol, the plugin refuses with the same message (see <doc:WhatTheMacrosRefuse>). The way out is a class in your test target: see <doc:WriteASpyByHand>.
- A protocol declared inside another type, or one that is `private` or `fileprivate`, can't be seen from the test target, so it gets no spy.
- Two modules the test target reads that mark protocols of the same name would both get a spy of the same name. That is an error at both protocols' lines: rename one, or remove the marker from one and write its spy in the test target.

### Trusting the plugin in Xcode

When Understudy is a remote package, Xcode asks once to trust `GenerateSpiesPlugin` and the Understudy macros before it builds them. On CI, `xcodebuild` takes `-skipPackagePluginValidation` and `-skipMacroValidation` instead. `swift build` and `swift test` never ask.

## See Also

- <doc:GenerateADoubleNextToYourProtocol>
- <doc:WriteASpyByHand>

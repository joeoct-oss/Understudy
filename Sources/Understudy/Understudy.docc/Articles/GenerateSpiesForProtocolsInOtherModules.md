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

### Run the plugin in a package

In `Package.swift`, add `GenerateSpiesPlugin` to the test target's plugins. The test target depends on the `Understudy` product, as for any test that uses a spy:

<!-- not compiled: a package manifest -->
```swift
.testTarget(
    name: "DomainTests",
    dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
    plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
)
```

A test target that runs the plugin without depending on `Understudy`, directly or through another target, stops the build with one message from the plugin that says what to add. On Swift 6.0, which tells the plugin the wrong targets for Understudy's products, any product of Understudy counts, so a target with only `UnderstudySamples`, which doesn't bring `Understudy`, gets past that message and its spy files fail with "no such module 'Understudy'" instead: add `Understudy` to its dependencies.

### Run the plugin in an Xcode project

For a test target in an Xcode project, such as an app's:

1. Add the Understudy package to the project, and link its `Understudy` product to the test target.
2. In the test target's Build Phases, open Run Build Tool Plug-ins, press +, and choose `GenerateSpiesPlugin`.
3. Build. Xcode asks once to trust the plugin: see <doc:GenerateSpiesForProtocolsInOtherModules#Trusting-the-plugin-in-Xcode>.

A test target that runs the plugin without linking `Understudy`, itself or through something it links, stops the build with one message from the plugin that says what to add.

[PluginSample](https://github.com/joeoct-oss/Understudy/tree/main/PluginSample) in Understudy's repository is a small app set up this way, with marked protocols in the app, a framework and a local package.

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

The build writes the spies again whenever a module they come from changes, so a spy never goes stale and there is no file to commit. An edit to one module writes only that module's spies again, and a build with no change writes none, so it doesn't compile your tests again. Xcode 16.4 and later still run the tool on every build to find that out, and SwiftPM 6.2 does on the build right after a fresh one.

### Which modules the plugin reads

The plugin reads the modules the test target depends on directly, from the same package or from a local package (one added with `.package(path:)`). It never reads a remote package, whatever its name, so a dependency's protocols get no spies from your test target. In each module it reads the Swift files in the module's own folder, not the ones another build plugin writes into that module, so a protocol another plugin generates gets no spy: write that spy by hand in the test target.

It doesn't read an executable target either. When one the test target depends on holds the marker, the build goes on with a warning that names the target: move the protocol to a library target, or remove the marker and write its spy by hand (see <doc:WriteASpyByHand>).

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

A test-support target is a plain target, so a release build, such as `swift build -c release`, builds it too. An internal protocol's spy needs `@testable import`, which a release build refuses, so a test-support target should read only modules whose marked protocols are public. Keep the spies of internal protocols on each test target instead.

### Which modules the plugin reads in an Xcode project

In an Xcode project, the plugin reads:

- The project's own targets that the test target links or depends on, such as a framework, and the app the tests run in. It reads the files Xcode compiles in each target, whether the project uses groups or synced folders.
- The products the test target itself links from local packages. A package the test target reaches only through the app isn't read, even though the tests can import it: link its product to the test target, or list it as below. The plugin reads each package's `Package.swift` as text to find a target's files, so it follows a product's `targets:` and a target's `path:`, `sources:` and `exclude:` written plainly, but not one built from a variable. A target or a product declared twice in two ways, such as under an `#if` and its `#else`, counts as not shown, since the text doesn't say which one the build takes.

It never reads a remote package. Xcode doesn't tell a plugin what a target depends on, so the plugin works this out from the project file. When it can't find the files of a local package's module, it says so in a warning. That happens when the package belongs to a workspace rather than the project, or when its manifest hides the files. A module whose files are only partly shown is left out whole.

A module linked for some platforms only, with the Filters column of the link phase or of the target's dependencies, gets its spies on those platforms only: the files the plugin writes are under the matching `#if`, such as `#if os(macOS)`. Put the tests that use them under the same `#if`. When the tests of another platform need those spies too, remove the filter. A line in the list file keeps the filter of the module or product it names.

In a package opened in Xcode, a dependency with `condition: .when(platforms:)` looks to the plugin like any other, so its spies stop the build at the link step on the other platforms. Put its marked protocols under an `#if` for its platforms, such as `#if os(macOS)`: their spies are written under the same one. `swift build` and `swift test` need nothing: there the plugin doesn't see the dependency.

To name a module yourself, add a file called `understudy-spies.txt` to the test target's folder, or to any folder above it inside the project's folder. When there are several, the nearest one to the tests counts, alone. Each line is a module and the folder of its Swift files, from the list file's own folder:

<!-- not compiled: the list file GenerateSpiesPlugin reads -->
```text
# Packages the workspace holds
Domain ../../Packages/Domain/Sources/Domain
```

- Blank lines, and lines that start with `#`, are skipped.
- The plugin reads every Swift file in the folder and the folders inside it.
- When several lines name the same module, only the first counts.
- A line replaces the module the plugin found under that name. It also replaces a module whose files are all in that folder, which puts a wrong name right, for example when an `.xcconfig` file sets a target's `PRODUCT_NAME`: the plugin doesn't read those files.
- The module is written as an import names it, so a target called `Domain-Core` is `Domain_Core`. Any other name stops the build with a message that gives the one to write.
- Save the file as UTF-8. One in another encoding stops the build with a message that names the file.
- A line that isn't a module and a folder, or whose folder has no Swift file, stops the build with a message that names the line.

A framework from another project in the same workspace isn't found, and there is no warning for it: name it in the list file.

### The marker

The marker is the line `// understudy:spy`, exactly, right above the protocol or above its attributes, with no blank line between. A doc comment may come before it.

- A line that is the marker with other slashes, spaces or letter case, such as `// Understudy: spy` or `/// understudy:spy`, is a warning at that line, and the protocol gets no spy. Any other spelling, such as `// understudy:spyy`, is a plain comment: no warning and no spy.
- The marker above anything that isn't a protocol is a warning at that line.
- A protocol with ``GenerateSpies()`` and the marker gets one spy, from the macro, and a remark. When the macro sits inside `#if`, the written spy steps aside in the builds where the macro writes one, and when those `#if` branches cover every build the plugin writes no spy at all.

### What the spies look like

Each protocol gets the spy ``GenerateSpies()`` writes for it, so every rule under <doc:ScriptASpyAndReadItsCalls>, <doc:DoublePropertiesAndSubscripts> and <doc:DoubleGenericFunctionsAndActors> holds. On top of that:

- **Public and internal protocols.** A public protocol's spy goes in a file that imports its module plainly, and builds in any configuration. An internal protocol's spy goes in a file with `@testable import`, so it builds only where its module is compiled for testing, which SwiftPM does in debug builds and Xcode does where `ENABLE_TESTABILITY` is on, as it is for Debug in a new project.
- **Conditions.** A protocol inside `#if os(macOS)` gets its spy inside the same `#if`, so the test target still builds on other platforms. The imports of the protocol's file are copied too, with their attributes and conditions, but not `@_exported`, `@_implementationOnly` or `@_spiOnly`, which are about the module itself. The test target compiles that `#if`, so a custom flag the protocol's `#if` uses, such as `-D FEATURE`, must be set on the test target too.
- **Types.** The spy's file imports the protocol's module and every module the protocol's file imports. When two of them declare a type of the same name, the name is ambiguous in the spy even if it isn't in the protocol's file: write it with its module in the protocol, such as `Red.Token`.
- **Availability.** The protocol's `@available` attributes, those inside `#if` included, go on its spy. A spy for a protocol marked unavailable builds only with Swift 6.2 or later, as with ``GenerateSpies()``.
- **Isolation.** Built with Swift 6.2 or later, the spies are `nonisolated`, so they conform to your nonisolated protocols even in a test target whose code is isolated to the main actor by default. A protocol with a global actor, such as `@MainActor`, keeps it on its spy instead. A global actor inside `#if` isn't copied, as with ``GenerateSpies()``; the `nonisolated` spy conforms in every build.
- **Parents.** A marked protocol that inherits another marked one gets the forwarding spy ``GenerateSpies()`` writes, from any module the test target reads. A parent that needs a forwarding spy but has none is an error at the child's line that names the parent to mark. A parent with ``GenerateSpies()`` already has its spy, and a standard parent such as `Sendable` needs none. The check sees only the modules the plugin reads, so a parent from any other module, such as a remote package or a module the test target depends on only through another, is an error at the child even when ``GenerateSpies()`` spies it there. Parents in other modules follow the rules below.
- **A spy you already have.** When the test target already declares a type with the spy's name, such as a `UserStorageSpy` written by hand, the plugin writes none and says so in a remark. A spy another build plugin on the test target writes counts as one you have when that plugin comes before `GenerateSpiesPlugin` in the test target's `plugins` list, since the plugin sees only what earlier plugins write. In an Xcode project it sees nothing another plugin writes, so remove the marker there instead. Delete yours to use the written one. A spy you wrote inside `#if` replaces the written one only in those builds, and the plugin writes its spy for the rest. Yours in each branch of an `#if` and its `#else`, or of a whole `#elseif` chain, replace it in every build; the plugin works that out while the conditions name up to 16 different flags and platforms. Past that, the plugin writes its spy and steps it aside wherever yours is compiled.

### Parents in other modules

A parent counts when the child's module can see it, as Swift decides: declared in that module, or imported.

- An import of the whole module, such as `import Domain`, counts in the builds where its `#if` holds. Whole imports in an `#if` and its `#else` count together.
- A scoped import, such as `import protocol Domain.Store`, brings in the spy the plugin writes for `Store`, but not one ``GenerateSpies()`` writes inside `Domain`. A child whose only spy for its parent comes that way is an error: import the whole module instead.
- A parent written with its module, such as `Domain.Store`, is looked up in that module only. When ``GenerateSpies()`` spies it there, the child's spy forwards to `Domain.StoreSpy`. When it is only marked there, it's an error, because the plugin writes that spy in the test target, where `Domain.StoreSpy` doesn't exist: write the parent's plain name.
- A child can't inherit two parents of the same name from different modules, such as `Depot.Store` and `Store`: both spies would be stored as `storeSpy`. ``GenerateSpies()`` refuses it.
- The check follows the imports the child's file writes, not re-exports. A parent that a module re-exports, through `@_exported import` or a facade module, is an error at the child even when Swift sees it: import the parent's own module in the child's file.
- A parent whose spy you wrote by hand in the test target is an error, unless a module the test target reads also gets a spy for it in other builds: the spy the plugin writes forwards only to spies it writes.
- A parent's ``GenerateSpies()`` inside `#if` isn't checked against the child's conditions; the compiler judges each build.

### Errors, warnings and remarks

An error about a protocol points at its own line, so Xcode and `swift build` show it there, and the build stops before the spies compile. A warning or a remark lets the build go on. Each row quotes a part of the message that is always the same.

<!-- message sites: 36 -->
| The message says | Kind | Cause | Way out |
|---|---|---|---|
| `The spy plugin can't write this spy either` | Error | ``GenerateSpies()`` refuses the protocol too, for the reason the message starts with. <doc:WhatTheMacrosRefuse> lists them all. | Remove the marker and write a class or an actor with ``GenerateSpies()`` in the test target. See <doc:WriteASpyByHand>. |
| `is declared inside another declaration` | Error | The plugin writes spies only for protocols at the top level of a file. | Move the protocol out, or write its spy by hand. |
| `so a spy in the test target can't see it; make it internal or public` | Error | The protocol is `private` or `fileprivate`. | Make it internal or public. |
| `which a plain import of its module can't see` | Error | The protocol has `@_spi`, even inside `#if`. | Write its spy by hand in the test target, or drop the `@_spi`. |
| `which has no spy for its spy to forward to` | Error | A parent of the protocol has no spy in a module the test target reads and the child's file imports. | Mark the parent too. See <doc:GenerateSpiesForProtocolsInOtherModules#Parents-in-other-modules>. |
| `whose spy the test target writes by hand` | Error | The written spy forwards only to spies the plugin or the macro writes. | Remove the parent's spy from the test target, or write the child's by hand too. |
| `with its module's name, which its spy can't forward to` | Error | The parent is written `Domain.Store` and is only marked there. | Write its plain name, `Store`. |
| `through a scoped import of` | Error | `import protocol Domain.Store` doesn't bring in the spy ``GenerateSpies()`` writes in `Domain`. | Import the whole module. |
| `and both spies would be named` | Error, at both protocols | Two modules the test target reads mark protocols of the same name. | Rename one, or remove its marker and write its spy by hand. See below. |
| `understudy-spies can't read this file, so it can't look for` | Error, at that file | The system can't open a source file; its reason follows. | Fix what the reason names, such as the file's permissions. |
| `understudy-spies can't read this file as UTF-8` | Error, at that file | A source file has another encoding. It can be one no target compiles, since the plugin reads every Swift file in a folder named in `understudy-spies.txt`. | Save it as UTF-8. |
| `runs the spy plugin but doesn't depend on Understudy` | Error | The test target of a package has no `Understudy` product. | Add it to the target's `dependencies`. |
| `runs the spy plugin but doesn't link Understudy` | Error | The test target of an Xcode project has no `Understudy` product. | Add it under Build Phases, Link Binary With Libraries. |
| `isn't a Swift target, so it can't hold spies` | Error | The plugin is on a target with no Swift code of its own, such as a C one. | Move the plugin to the Swift test target. |
| `has a line break, which the plugin's lists of files can't hold` | Error | The path of a source file holds a line break. | Rename the file or the folder. |
| `the project file has no target` | Error | Xcode builds a target the saved project file doesn't hold yet. | Save the project and build again. |
| `List the modules to read in` | Error | The Xcode project file can't be read, and no `understudy-spies.txt` takes its place. | Name each module in that file. |
| `GenerateSpiesPlugin: can't read this file.` | Error, at `understudy-spies.txt` | The system can't open the list file; its reason follows. | Fix what the reason names. |
| `GenerateSpiesPlugin: can't read this file as UTF-8` | Error, at `understudy-spies.txt` | The list file has another encoding. | Save it as UTF-8. |
| `expected a module and the folder of its Swift files` | Error, at the line of the list file | The line isn't a name, a space and a folder. | Write it as `Domain ../Packages/Domain/Sources/Domain`. |
| `isn't a module name. Write the name an import uses` | Error, at the line of the list file | The line starts with a target's name, such as `Domain-Core`. | Write the name the message gives, `Domain_Core`. |
| `no Swift file for` | Error, at the line of the list file | The folder holds no Swift file, or doesn't exist. | Correct the folder, which starts from the list file's own. |
| `can't find the Swift files of` | Warning | The test target links a module the project file doesn't lead to. | Name it in `understudy-spies.txt`. |
| `can't tell which platforms` | Warning | The project file gives the module's link a platform filter the plugin doesn't know. | Name the module in `understudy-spies.txt`. |
| `is an executable target, so its protocols marked` | Warning | The plugin reads no executable target. | Move the protocol to a library target, or remove the marker and write its spy by hand. |
| `looks like the spy marker, which is written exactly` | Warning | The comment has other slashes, spaces or letter case. | Write `// understudy:spy`. |
| `marks the protocol on the line right below it, and there is none here` | Warning | The marker is above something else, or a blank line follows it. | Move it right above the protocol. |
| `has @GenerateSpies, which already writes its spy` | Remark | The protocol has the macro and the marker. | Remove one of the two. |
| `in every build, so` | Remark | The macro writes the spy in each branch, so the plugin writes none. | Remove the marker, or the macro. |
| `writes its spy only where that condition doesn't hold` | Remark | The macro is inside `#if`, so the plugin writes the spy for the other builds. | Nothing, if that is what you want. |
| `remove that one to use the written spy` | Remark | The test target already declares a type with the spy's name. | Remove yours to use the written one. |
| `is written only where that one isn't` | Remark | The test target declares the spy's name inside `#if`. | Nothing, if that is what you want. |
| `isn't a list understudy-spies wrote`, `unknown command`, `expected '--<option> <value>' at` | Error | The plugin and its tool disagree, which is a bug in Understudy. | [Report it](https://github.com/joeoct-oss/Understudy/issues) with the whole message. |

Two marked protocols of the same name are an error when one of them has no `#if` around it, or both have the same conditions. Under different conditions, such as `#if os(macOS)` and `#if os(Linux)`, the plugin reports nothing, and if both conditions hold in one build the compiler reports the two spies there. It reports nothing either for a protocol whose conditions can never all hold, such as `FEATURE && !FEATURE`, or name more than 16 flags and platforms; the compiler still stops a real clash. A spy you write in place of one of them needs another name, such as `LedgerStoreSpy`: one named `StoreSpy` would stop the plugin writing the other module's `StoreSpy` too.

### What a passing check promises

The plugin checks every module's protocols before the compiler sees the spies, so most mistakes show at the protocol's own line. The check reads the sources, not the build's flags, so it reports a mistake in any build on every platform: a child only macOS compiles whose parent has no spy stops the Linux build too. Where it can't tell whether something compiles, it lets it through. The compiler stays the final word, and a mistake the check lets through shows as a compiler error in the written spy.

### Trusting the plugin in Xcode

When Understudy is a remote package, Xcode asks once to trust `GenerateSpiesPlugin` and the Understudy macros before it builds them. `swift build` and `swift test` never ask, so a package that runs its tests with `swift test` on CI needs nothing.

A CI machine can't answer the prompt. Xcode keeps the plugins and macros you trusted in `plugins.json` and `macros.json` in `~/Library/org.swift.swiftpm/security/`, each entry tied to the package's revision. Copying those two files from a Mac where you trusted Understudy into the same folder on the CI machine, before `xcodebuild` runs, trusts exactly what you trusted: a plugin or macro another package brings, or an Understudy update, stops the build until you trust it on your Mac and copy the files again. Understudy's own checks can't run this step, since the first trust takes a person.

Don't pass `-skipPackagePluginValidation` to `xcodebuild` for the plugin: it trusts every package build plugin in the build, not only Understudy's, including ones a later dependency update adds, without any review. For the macros alone, `-skipMacroValidation` also works, with the same reach over every macro in the build.

## See Also

- <doc:GenerateADoubleNextToYourProtocol>
- <doc:WriteASpyByHand>

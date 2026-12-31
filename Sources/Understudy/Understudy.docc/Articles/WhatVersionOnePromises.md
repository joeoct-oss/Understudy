# What 1.x promises

What every 1.x version keeps, what a minor version may change, and the few exceptions so far.

## Overview

From 1.0.0 on, versions follow [Semantic Versioning](https://semver.org/). A change that would break any promise here waits for 2.0.0.

- **Your tests keep compiling.** Nothing public in one 1.x version is removed or renamed in a later one, no signature, argument label or default changes, and no protocol gains a requirement you'd have to write. [CI](https://github.com/joeoct-oss/Understudy/blob/main/.github/workflows/ci.yml) compares the public API of every library, `Understudy`, `UnderstudySamples` and `UnderstudyHTTP`, with the latest release, builds a use of every macro with each of its argument labels, and fails a change that breaks this.
- **The code the macros write can improve in a minor version,** as long as code that uses the double still compiles. An initializer argument can gain a default, and a requirement the macros refused can become one they write. Their error messages and fix-its can be reworded.
- **The spies the plugin writes stay where your tests expect them.** `GenerateSpiesPlugin` keeps its name, and so does its marker, `// understudy:spy`. A marked protocol keeps its spy, with the name and the API ``GenerateSpies()`` gives it. A module the plugin reads today is still read. In an Xcode project, `understudy-spies.txt` keeps its name, the folders it is looked for in, and the form of its lines. See <doc:GenerateSpiesForProtocolsInOtherModules>.
- **The rest of the plugin can change in a minor version.** It can read more modules, write a spy for a protocol it refused, and word its messages another way. What it keeps in its own build folder can change too: the names of the files it writes, the lists its commands pass each other, and its tool's command line. No project should read those.
- **The same toolchains keep working:** Swift 6.0 or later, in Swift 5 or Swift 6 language mode, and swift-syntax 602 or later. The swift-syntax range only grows.
- **The same platforms keep working:** the ones <doc:SetUpUnderstudy> lists.
- **Bug fixes come in patch versions.** A change in behaviour your tests could notice, other than a fix, waits for a minor version and is listed in the [CHANGELOG](https://github.com/joeoct-oss/Understudy/blob/main/CHANGELOG.md).

### The exceptions so far

Each is narrow, and the compiler points at every line to change.

**1.3.0 raised the platforms.** They went from iOS 13, macOS 10.15, tvOS 13 and watchOS 6 to the versions `TestClock` and `UnderstudyHTTP` already needed. A project that deploys below them stays on 1.2.

**1.3.0 made two stub helpers throw.** `StubResponse.json(_:)` and `TestJWT.unsigned(expiresAt:claims:)` need `try`, where they used to record an issue and answer a made-up value. Add `try`, and `throws` to a test that doesn't throw yet.

**1.4.0 gave `@Sample` two new behaviours:**

- It also writes `static func samples(_ count: Int) -> [Self]`, so a struct that already declares `samples(_ count: Int)` gets a redeclaration error. Rename that member. An overload with another parameter type, such as `samples(_ value: String)`, still compiles.
- A struct that declares its own `init` gets a `sample(...)` that calls that `init`, where it used to call the memberwise one. With several `init`s, whatever their labels, mark the one to call with `@SampleInit`. An `init` inside `#if` can't be marked, so declare the one to call outside it. A parameter whose type has no `sample()` of its own needs a default in the `init`, since a property's initial value is no longer used.

**1.6.0 changed two cases of typed `throws`:**

- The spy of a requirement written `throws(Swift.Never)` is a plain `Spy`, as one written `throws(Never)` always was. A test that scripted an error on it with `willThrow` no longer compiles: drop that line, since the requirement can't throw.
- `@GenerateSpies` refuses a typed `throws` of a type that names `understudyCaughtError`, a name its spy uses: rename that type.

**1.7.0 records a generic parameter constrained to a `~Copyable` protocol in another type.** For `func put<Item: Record>(_ item: Item)` with `protocol Record: ~Copyable`, the spy's type is `Spy<any Record & Copyable, Void>`, where it was `Spy<any Record, Void>`. Only code that writes that type out has to change: Swift converts the values themselves. The same goes for `Iterable`, the protocol Swift 6.4 brought, and for one of Swift's own protocols under another name, such as `Item: Matched` with `typealias Matched = Equatable`. For any other protocol the two are one type. See <doc:DoubleGenericFunctionsAndActors>.

**1.7.0 reads a thrown `Never` however it is written.** The spy of a function, an `init` or a subscript's `get` written `throws((Never))`, or with a space, a comment or backticks in `Swift.Never`, is a plain `Spy`, as in 1.6.0 for `throws(Swift.Never)`. A test that scripted an error on it with `willThrow` no longer compiles: drop that line.

**1.7.0 gave the doubles of streams a new member.** For a requirement that returns an `AsyncStream`, or an `AsyncThrowingStream` that fails with `any Error`, the macro also writes a member named after it with `Feeds` added, such as `pricesFeeds` for `prices(for:)`. See <doc:FeedAStreamToTheCodeUnderTest>.

- A double or a protocol that already declares a member of that name gets a redeclaration error: rename that member.
- A requirement that returns a type of your own named `AsyncStream` or `AsyncThrowingStream` gets a spy that doesn't build, since the macro sees only the name: write the type with its module, such as `Market.AsyncStream<Int>`.

**1.7.0 writes an executor in the spies of some actor protocols.** When the protocol has a requirement on the actor that isn't `async`, its spy now has an `unownedExecutor`. A test that extends that spy with an `unownedExecutor` of its own gets a redeclaration error: remove yours. The same goes for an `init(forwardingTo:)` you added to any spy with exactly the parameters the macro now writes, such as `some Store`. See <doc:SpyOnAWorkingFake>.

**1.7.0 marks the spy of a deprecated protocol as deprecated too.** A protocol whose `@available` marks it deprecated, renamed or obsoleted passes that mark on to its spy, so a test that uses the spy gets the warning that code using the protocol gets. Only a build that treats warnings as errors stops: move the test off the protocol, or let that warning through.

## See Also

- <doc:SetUpUnderstudy>
- <doc:WhatTheMacrosRefuse>

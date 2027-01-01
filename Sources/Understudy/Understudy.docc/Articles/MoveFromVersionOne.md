# Move from 1.x to 2.0

What 2.0 changes, who meets each change, and the code to write in its place.

## Overview

Most projects change one line, the version in the package's requirement, and need Swift 6.2. The rest of this page is for the cases below:

| You have | Read |
|---|---|
| Swift 6.1 or earlier, or Xcode 16 | [Swift 6.2](#Raise-Swift-to-62) |
| XCTest tests | [XCTest](#Check-your-XCTest-tests) |
| The spy of an actor, in front of a working fake, with a function that takes an `inout` argument | [Actors](#Drop-the-answer-of-an-inout-function-on-an-actor) |
| `OAuthErrorCode` or `BearerTokenError` written out | [Error codes](#Write-the-auth-error-codes-as-values) |
| A double written by hand, with static spies or a working fake | [Doubles by hand](#Rename-two-things-in-doubles-written-by-hand) |
| A version before 1.7 | [Earlier versions](#Coming-from-an-earlier-1x-version) |

Move in this order:

1. Update to the latest 1.x version and run the tests, so what fails later comes from 2.0.
2. Ask for 2.0 in your manifest, or in Xcode under Package Dependencies. `from: "1.9.0"` never picks it up.
3. Build, and fix what the compiler points at. Where a name changed, it offers the new one.
4. Run the tests. An XCTest test that passed by mistake now fails.

<!-- not compiled: a package manifest -->
```swift
.package(url: "https://github.com/joeoct-oss/Understudy", from: "2.0.0")
```

### Raise Swift to 6.2

2.0 needs Swift 6.2 or later, which Xcode 26 has. Your own targets can stay in Swift 5 mode. With an older Swift, SwiftPM stops before it builds anything:

```
error: 'understudy': package 'understudy' is using Swift tools version 6.2.0 but the installed version is 6.1.3
```

A project that can't move yet stays on 1.9. The platforms are the same as in 1.9: see <doc:SetUpUnderstudy>.

### Check your XCTest tests

A problem Understudy finds now fails an XCTest test on every Swift version. Before Swift 6.4, XCTest didn't hear about an unmet expectation or a request no route matched, so the test passed. Swift Testing tests see no change.

- **A test that starts to fail** had that problem all along. Fix what it reports, or take out the expectation it doesn't need.
- **A test that compared what `verify()` gives back** reports each problem twice. Call `verify()` alone.

In 1.x:

<!-- not compiled: 1.x code, which 2.0 reports twice -->
```swift
XCTAssertEqual(mailbox.deliverSpy.verify(), [])
```

In 2.0:

```swift
final class NewsletterTests: XCTestCase {
    func testSendsOneLetter() {
        let mailbox = MailboxSpy()
        mailbox.deliverSpy.expect(times: 1)

        Newsletter(mailbox: mailbox).send()

        mailbox.deliverSpy.verify()
    }
}
```

<doc:UseUnderstudyInXCTestTests> has the rest, such as verifying in a teardown block.

### Drop the answer of an inout function on an actor

The spy of an actor passes a function that takes an `inout` argument and isn't `async` on to its working fake, as it does with every other function. In 1.x it kept the call, and `init(forwardingTo:)` took a first answer when the function returns something. That argument is gone.

In 1.x:

<!-- not compiled: 1.x code, whose last argument is gone -->
```swift
let office = TicketOfficeSpy(
    forwardingTo: WorkingTicketOffice(),
    take: 0
)
```

In 2.0:

```swift
let office = TicketOfficeSpy(forwardingTo: WorkingTicketOffice())
// `var` because `take` changes it.
var wanted = 3

let sold = await office.take(&wanted)

#expect(sold == 2)
#expect(wanted == 1)
```

To keep the old answer, script it: `office.takeSpy.willReturn(0)`. Two cases need a look of their own:

- **Where you passed no such argument, the compiler is silent,** and the calls now reach the fake. That is a function that returns nothing, or one whose answer had a default, such as `0` or `nil`.
- **The spy may have two members it didn't have,** an `unownedExecutor` and an `init(forwardingTo:)`. If you added one of your own in an extension, the compiler reports a redeclaration: remove yours.

### Write the auth error codes as values

`OAuthErrorCode` is a struct with static values, no longer an enum, so a test can answer with a code another standard defines. `BearerTokenError` changed the same way and is now `BearerErrorCode`, since it never was a Swift `Error`.

Calls such as `.oauthError(.invalidGrant)` and `.unauthorized(.invalidToken)` stay as they are. Four things change:

- **The name `BearerTokenError`**, where you wrote it out. The compiler offers `BearerErrorCode`.
- **A `switch` over a code** needs a `default`.
- **`init(rawValue:)`** takes any code and no longer gives an optional. Drop the `if let` or `guard let` around it. A comparison of its result with `nil` still compiles, with a warning, and is never true.
- **A code printed in a string** reads as it is sent, `invalid_grant`, where it read `invalidGrant`.

In 1.x:

<!-- not compiled: 1.x code, whose type and optional are gone -->
```swift
func refusal(named name: String) -> StubResponse {
    guard let code = BearerTokenError(rawValue: name) else {
        return .status(401)
    }
    return .unauthorized(code)
}
```

In 2.0:

```swift
func refusal(named name: String) -> StubResponse {
    .unauthorized(BearerErrorCode(rawValue: name))
}
```

### Rename two things in doubles written by hand

Doubles the macros or the plugin write need nothing here.

**`PropertySpy.setIsForwarded(_:)` is now `shouldForwardSet(of:)`.** The compiler offers the new name. In a double in front of a working fake, in 1.x:

<!-- not compiled: 1.x code, with the old name -->
```swift
set {
    if volumeSpy.setIsForwarded(newValue) {
        radio.volume = newValue
    }
}
```

In 2.0:

```swift
set {
    if volumeSpy.shouldForwardSet(of: newValue) {
        radio.volume = newValue
    }
}
```

**`StaticSpies.withFreshSpies` has another type,** so a `@MainActor` test can hand it its body. A double that spells the closure's type out no longer conforms: write `FreshSpiesRun`, its name, and give it a function, since Swift 6.2.0, which Xcode 26.0 has, refuses a closure as this type. In 1.x:

<!-- not compiled: 1.x code, with the old type -->
```swift
enum SpyLighthouse: StaticSpies {
    @TaskLocal static var flashesSpy = Spy<Void, Int>(returning: 0)

    static let withFreshSpies: @Sendable (_ test: () async throws -> Void) async throws -> Void = { test in
        try await $flashesSpy.withValue(Spy(returning: 0)) {
            try await test()
        }
    }
}
```

In 2.0:

```swift
enum SpyLighthouse: StaticSpies {
    @TaskLocal static var flashesSpy = Spy<Void, Int>(returning: 0)

    static let withFreshSpies: FreshSpiesRun = runWithFreshSpies

    private nonisolated(nonsending) static func runWithFreshSpies(
        _ test: nonisolated(nonsending) () async throws -> Void
    ) async throws {
        try await $flashesSpy.withValue(Spy(returning: 0)) {
            try await test()
        }
    }
}
```

If the function hands `test` to another function of your own, mark that function and its parameter `nonisolated(nonsending)` when the compiler says that sending `test` risks a data race.

### Coming from an earlier 1.x version

1.x made nine exceptions to its promise. A project that skips versions meets them together with the changes above. The compiler points at every line to change.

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

- <doc:WhatVersionTwoPromises>
- <doc:SetUpUnderstudy>
- <doc:UseUnderstudyInXCTestTests>

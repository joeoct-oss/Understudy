# Give each test its own static spies

Keep tests that run in parallel from seeing each other's calls to a static requirement.

## Overview

A static requirement, such as `static func hour()`, has one spy for the whole type, and Swift Testing runs tests in parallel. Without care, one test's scripted answer or calls show up in another. Understudy keeps the static spies in a box per test.

### Name the double in a trait

On a class double, put `.freshSpies(...)` on the suite or the test. Each test then gets its own static spies, which its child tasks and `async let` see too:

```swift
@GenerateSpies
final class SpySundial: Sundial {
    @Spied static func hour() -> Int?
}

@Suite("Greetings", .freshSpies(SpySundial.self))
struct GreetingTests {
    @Test("Greets the morning")
    func greetsTheMorning() {
        SpySundial.hourSpy.willReturn(8)

        #expect(greeting(by: SpySundial.self) == "Good morning")
    }
}
```

`@SpiedProperty static var` works the same way. A static spy has no initializer to take its first answer, so it starts as `nil`, `()`, `""`, `0`, `false` or empty, and the test scripts any other with `willReturn`. A static function that returns an `AsyncStream`, or an `AsyncThrowingStream` that fails with `any Error`, needs no script: each call that has none gets a stream the test feeds. A static property gets no feed. See <doc:FeedAStreamToTheCodeUnderTest>.

### Run the body with fresh spies

A trait can't name a spy class the macro writes next to a protocol, because Swift doesn't look into macro expansions from a macro's arguments. Run the test's body in `withFreshSpies` instead, which does the same for the code inside it:

```swift
try await MetronomeSpy.withFreshSpies {
    MetronomeSpy.beatSpy.willReturn(3)

    #expect(MetronomeSpy.beat() == 3)
}
```

Without `.freshSpies(...)` or `withFreshSpies`, every test shares one set of static spies.

Each spy class has static spies of its own: `withFreshSpies` on the spy of a protocol that inherits another leaves the parent's spy with the shared ones, so run the body inside both.

Static spies can also stand in front of a type that works, in one test, with `forwardStatics(to:)`: see <doc:SpyOnAWorkingFake>.

### Limits

- **Swift 6.1 or later** for `.freshSpies(...)`, which is a test scoping trait.
- **Tasks that leave the test** don't see its spies: a detached task or Dispatch work reads the shared ones, because task locals don't cross them. Child tasks and `async let` do see them.
- **A spy class next to a protocol** can't be named in a trait, so its tests use `withFreshSpies`, as above.
- **A test on the main actor** can't hand its body to `withFreshSpies`, which runs it on no actor. Mark the test `nonisolated`, also where the test target is on the main actor by default.
- **With the upcoming feature `NonisolatedNonsendingByDefault` on**, which Xcode's *Approachable Concurrency* setting includes, a body handed to `withFreshSpies` in Swift 6 mode can't use a value that isn't `Sendable` and that the test was given, such as a property of its suite. Create that value in the test.
- **A static requirement whose answer has no obvious first value**, such as `Date`, is refused, since no initializer takes its first answer. Make it optional. A function that returns a stream the test feeds, as above, isn't refused.

## See Also

- <doc:DoubleAProtocolThatDeclaresAnInitializer>
- <doc:SpyOnAWorkingFake>
- ``FreshSpies``
- ``StaticSpies``

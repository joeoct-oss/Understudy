# Test code that waits

Check what your code does while a call is in flight, wait for a call another task makes, and move time without waiting for it.

## Overview

Code that waits, for the network, for another task or for time to pass, is where tests turn slow or flaky. Understudy gives a test four ways to stay in charge: it can hold a call to an `async` requirement, wait for a call that another task makes, feed an async stream one value at a time with a ``StreamFeed``, and move a ``TestClock`` instead of sleeping. Each runs at the speed of the code, with no real waiting.

### Hold a call

A spy for an `async` requirement can hold its next call. The test then checks what the screen shows while the call waits, and resumes it with the answer it chooses:

```swift
let refresh = feed.refreshSpy.holdNextCall()
let task = Task { await screen.reload() }

await refresh.arrived()
#expect(screen.isLoading)

refresh.resume(returning: ())
await task.value
#expect(!screen.isLoading)
```

`resume(throwing:)` fails the call instead, and `resumeWithScriptedAnswer()` gives the answer the spy was scripted with. Calls the test doesn't hold answer at once. See ``HeldCall``.

### Wait for a call

When the code under test calls a double from a task of its own, the test waits for that call instead of sleeping:

```swift
screen.startPolling()

let page = try #require(await feed.pageSpy.nextCall())
#expect(page == 1)
```

`nextCall()` gives each call once, in order, or `nil` when none comes in time: one second by default, or the time `within:` gives.

### Move time with a test clock

Code that sleeps, such as a retry delay, a debounce or a timeout, takes a clock, with the real one as its default:

```swift
final class Greeter: Sendable {
    private let clock: any Clock<Duration>

    init(
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.clock = clock
    }

    func greet(_ name: String) async throws -> String {
        try await clock.sleep(for: .milliseconds(400))
        return "Hello, \(name)"
    }
}
```

The test passes a ``TestClock`` and moves it, so no real time passes:

```swift
@Test("Greets by name once the test clock passes the delay", .timeLimit(.minutes(1)))
func greetsAfterTheDelay() async throws {
    let clock = TestClock()
    let greeter = Greeter(clock: clock)

    async let greeting = greeter.greet("ana")
    await clock.advance(by: .milliseconds(400))

    #expect(try await greeting == "Hello, ana")
}
```

The time limit turns a sleep the clock never wakes into a failure instead of a stalled run, and `async let` keeps the sleeping work inside the test, so the limit can cancel it. Cancelling a test doesn't cancel an unstructured `Task`, so a test that waits on one still stalls: start the sleeping work as child work of the test.

### How the test clock moves

- `now` starts at zero, and the clock never goes back: `advance(to:)` with an instant in the past moves nothing.
- `advance(by:)` and `advance(to:)` wake each sleep the window reaches, in deadline order, with `now` set to each sleep's deadline as it wakes. A sleep that starts during the advance, inside the window, wakes in the same call. `advance()` lets ready work run without moving time, and `run()` moves on until nothing waits.
- A sleep until a deadline already reached returns at once, and a cancelled sleep throws `CancellationError`, as the system clocks do.

What `advance` promises:

- A woken task reads `now` as the deadline it woke at, until it sleeps again or the next advance ends, so its next sleep counts from when it woke.
- After each wake, `advance` lets other tasks run until the woken code sleeps on the clock again, even when it hops across actors and the main actor, and wakes that sleep in the same call. It waits up to 10 ms of real time for this. Before the first wake it lets work run for 10 ms too, and for up to 100 ms while nothing sleeps on the clock, so a task just started reaches its first sleep.
- Woken code that takes longer, such as code waiting on real network or disk work, may still be running when `advance` returns, because Swift has no public way to know when every task has reached its next suspension. It never misses its deadlines, though: a sleep it starts later, inside the window the clock has passed, returns at once.
- A sleep from a task the clock never woke, started after `advance` returns, counts from the clock's time then.

The clock's limits:

- **It only helps code that takes a clock.** Code that calls `Task.sleep(for:)` directly still waits for real; change it to `clock.sleep(for:)` with the clock as a parameter.
- **Another package's `TestClock`.** A widely used clocks package has a type with the same name. A test target that imports both writes `Understudy.TestClock`.

## See Also

- ``HeldCall``
- ``StreamFeed``
- ``TestClock``
- <doc:FeedAStreamToTheCodeUnderTest>
- <doc:TestRetriesAndTimeouts>
- <doc:WriteASpyByHand>

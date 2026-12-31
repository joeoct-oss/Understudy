# Check that a mock was used

Say which calls a double must get, and have the test fail when they don't happen, or when a call nobody expected does.

## Overview

A spy is lenient: it records calls and answers, and the test reads what it needs. Give a spy an expectation and it becomes a strict mock, which `verify()` checks:

```swift
analytics.trackSpy.expect("checkout")
analytics.trackSpy.expect(times: 2) { event in
    event.hasPrefix("view")
}

checkout.complete()

analytics.trackSpy.verify()
```

`verify()` reports every expected call that didn't happen and every call nobody expected, as Swift Testing issues at the test's line. `expectNoCalls()` makes any call a failure.

### Expect a range of calls

`times:` also takes a range, for a count that may vary, such as `expect("opened", times: 1...)` for at least once or `expect(times: 1...5) { event in event.hasPrefix("view") }` for between one and five. <doc:ExpectARangeOfCalls> shows them at work.

- Every range type works: `1...`, `1...5`, `1..<5`, `...3` and `..<3`.
- A count outside the range is reported with the range in words, such as "expected at least 1 call with opened, got 0 calls" or "expected between 1 and 5 calls with a matching input, got 6 calls". A half-open range reads as the counts it holds: `1..<5` is "between 1 and 4", and `..<3` is "at most 2".
- A call a range accepts is expected, so a strict spy doesn't report it, and `times: 0...` allows calls without asking for any.
- A range with no count in it, such as `5..<5`, can never be met, so it is reported as "expected a range of calls with no count in it", and the test keeps running.
- An integer, or no `times:` at all, still asks for an exact count.

### Verify at the end of every test

With `.verifiesMocks` on a test or a suite, every spy given an expectation is checked when the test ends, so a forgotten `verify()` can't pass silently. An unmet expectation is reported at its `expect` line. After the checks, it ends the streams that the test's ``StreamFeed``s still hold open, so code that is still reading one stops with the test. When tests share a spy, such as a static one, each ends the streams of its own calls; ``StreamFeeds`` says more:

```swift
@Test("Paying sends one payment event", .verifiesMocks)
func payingSendsOnePaymentEvent() {
    analytics.trackSpy.expect("paid")

    payment.confirm()
}
```

- An expectation not met is reported at its `expect` line, and a call nobody expected at the test.
- A spy with no expectations is never checked, so lenient stays the default.
- It covers ``Spy`` and ``ThrowingSpy``, static spies, a spy whose input isn't `Sendable`, expectations set in a suite's `init`, and each case of a parameterized test on its own. It works next to `.freshSpies`.
- `verify()` still works, for a check in the middle of a test, and a problem it reported isn't reported again.

Its limits:

- **It needs Swift 6.1 or later**, where test traits can wrap a test. On Swift 6.0 it doesn't exist, and `verify()` works as before.
- **It doesn't see an `expect` called from a detached task or from Dispatch work**, because task locals don't reach those. Set expectations in the test, or call `verify()` for those spies.
- **It checks after the test returns**, off the test's actor, so an input that other work still changes then is matched as it is then.
- **It is opt-in.** A strict spy without the trait still needs `verify()`.

### In an XCTest test

Spies, held calls and the test clock work in an XCTest test as they are. `verify()` needs one thing more: it reports what it finds to Swift Testing, and before Swift 6.4 XCTest doesn't hear it, so a test that only calls `verify()` passes when it should fail. Assert on what `verify()` gives back, the list of problems it found, which works on every Swift version:

```swift
import Testing
import Understudy
import XCTest

final class CheckoutTests: XCTestCase {
    func testPaysOnce() {
        let payments = PaymentsSpy()
        payments.chargeSpy.expect(times: 1)

        Order(payments: payments).pay()

        XCTAssertEqual(payments.chargeSpy.verify(), [])
    }
}
```

- The file imports `Testing` too: `expect` and `verify()` take the test's line from it, and without the import Swift says "no macro named '_sourceLocation'".
- From Swift 6.4 on, a problem shows twice, once from each of the two.
- `.verifiesMocks` and `.freshSpies(_:)` are Swift Testing traits, so an XCTest test verifies each spy itself, and gets fresh static spies with `withFreshSpies`.

### When to use a mock

Check state first: what the screen shows, what the store holds. Keep a mock for an effect the user relies on that leaves no state to read, such as an event sent or a message posted.

## See Also

- <doc:ScriptASpyAndReadItsCalls>
- ``VerifiesMocks``

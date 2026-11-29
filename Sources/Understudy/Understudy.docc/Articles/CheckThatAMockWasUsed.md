# Check that a mock was used

Say which calls a double must get, and have the test fail when they don't happen, or when a call nobody expected does.

## Overview

A spy is lenient: it records calls and answers, and the test reads what it needs. Give a spy an expectation and it becomes a strict mock, which `verify()` checks:

```swift
analytics.trackSpy.expect("checkout")
analytics.trackSpy.expect(times: 2) { event in event.hasPrefix("view") }

checkout.complete()

analytics.trackSpy.verify()
```

`verify()` reports every expected call that didn't happen and every call nobody expected, as Swift Testing issues at the test's line. `expectNoCalls()` makes any call a failure.

### Verify at the end of every test

With `.verifiesMocks` on a test or a suite, every spy given an expectation is checked when the test ends, so a forgotten `verify()` can't pass silently. An unmet expectation is reported at its `expect` line:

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

`verify()` and the expectations need Swift Testing; everything else in Understudy works with any test framework.

### When to use a mock

Check state first: what the screen shows, what the store holds. Keep a mock for an effect the user relies on that leaves no state to read, such as an event sent or a message posted.

## See Also

- <doc:ScriptASpyAndReadItsCalls>
- ``VerifiesMocks``

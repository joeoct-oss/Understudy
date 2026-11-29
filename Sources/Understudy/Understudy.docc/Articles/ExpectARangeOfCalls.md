# Expect a range of calls

Expect at least one call, at most one, or between two counts, when the exact number of calls isn't the point of the test.

## Overview

An exact count pins a detail the test may not care about, such as how many photos a screen shows. Give `times:` a range instead:

```swift
analytics.trackSpy.expect("opened", times: 1...)
analytics.trackSpy.expect(times: 1...5) { event in event.hasPrefix("view") }
analytics.trackSpy.expect("closed", times: ...1)

gallery.browse()

analytics.trackSpy.verify()
```

The gallery must be opened at least once, show between one and five photos, and close at most once. Every range type works: `1...`, `1...5`, `1..<5`, `...3` and `..<3`. An integer, or no `times:` at all, still asks for an exact count.

### What a report says

A count outside the range is reported with the range in words, at the `expect` line under `.verifiesMocks`, as an exact count is: "expected at least 1 call with opened, got 0 calls", or "expected between 1 and 5 calls with a matching input, got 6 calls". A half-open range reads as the counts it holds, so `1..<5` is "between 1 and 4" and `..<3` is "at most 2".

### Allow calls without asking for any

A call a range accepts is expected, so a strict spy doesn't report it. `times: 0...` allows calls without asking for any, such as events the test doesn't care about:

```swift
analytics.trackSpy.expect("paid")
analytics.trackSpy.expect(times: 0...) { event in event.hasPrefix("debug") }

payment.confirm()

analytics.trackSpy.verify()
```

A range with no count in it, such as `5..<5`, can never be met, so it is reported as "expected a range of calls with no count in it", and the test keeps running.

## Where the rules live

- [Strict mocks](https://github.com/joeoct-oss/Understudy#strict-mocks) in the README: ranges, exact counts, and what `.verifiesMocks` checks.
- ``Spy`` and ``ThrowingSpy``, whose `expect` functions take an exact count or a range.

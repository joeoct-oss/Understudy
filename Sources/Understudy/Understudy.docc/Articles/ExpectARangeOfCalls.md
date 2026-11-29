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

The gallery must be opened at least once, show between one and five photos, and close at most once. When a count falls outside its range, the report names the range in words.

### Allow calls without asking for any

A strict spy reports a call no expectation accepts, so `times: 0...` lets the test allow events it doesn't care about:

```swift
analytics.trackSpy.expect("paid")
analytics.trackSpy.expect(times: 0...) { event in event.hasPrefix("debug") }

payment.confirm()

analytics.trackSpy.verify()
```

## Where the rules live

- [Strict mocks](https://github.com/joeoct-oss/Understudy#strict-mocks) in the README: which range types work, how a report words each one, what an empty range does, and what `.verifiesMocks` checks.
- ``Spy`` and ``ThrowingSpy``, whose `expect` functions take an exact count or a range.

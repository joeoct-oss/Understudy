### Fixed

- **Breaking:** a problem Understudy finds, such as an unmet expectation or a request no route matches, fails an XCTest test on every Swift version. Before Swift 6.4, XCTest didn't hear `verify()` or a `StubServer`, so a test with a problem passed. Such a test now fails: fix what it reports, or take out the expectation it doesn't need. Swift Testing tests see no change.

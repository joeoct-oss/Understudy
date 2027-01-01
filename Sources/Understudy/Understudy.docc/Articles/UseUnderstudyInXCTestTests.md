# Use Understudy in XCTest tests

Write the same doubles for an XCTest test, and have it fail on the same problems.

## Overview

Spies, held calls, the test clock, fixtures and the stub server work in an XCTest test as they do in a Swift Testing one, and a target can hold both kinds. A spy given an expectation is checked by `verify()`, which fails the test:

```swift
import Testing
import Understudy
import XCTest

final class CheckoutTests: XCTestCase {
    func testPaysOnce() {
        let payments = PaymentsSpy()
        payments.chargeSpy.expect(times: 1)
        addTeardownBlock { [chargeSpy = payments.chargeSpy] in chargeSpy.verify() }

        Order(payments: payments).pay()
    }
}
```

**Import `Testing` in the file too.** `expect`, `verify()` and `StubServer()` take the test's line from it. Without the import, Swift says "no macro named '_sourceLocation'".

**Give the teardown block the spy, not the whole double.** On Apple platforms the block runs on the main actor, and a double whose protocol isn't `Sendable` can't go there: Swift says "sending 'payments' risks causing data races". A spy of `Sendable` values can, so the block captures `chargeSpy` alone.

### In place of the traits

`.verifiesMocks` and `.freshSpies(_:)` are Swift Testing traits, so XCTest can't run them:

- **For `.verifiesMocks`**, call `verify()` in a teardown block, as above. It runs when the test ends, also when the test threw an error. Verify every strict spy there, in one block or several. Finish each ``StreamFeed`` the test leaves open there too.
- **For `.freshSpies(_:)`**, make the double in the test. Its spies are then new, whatever other tests did. Static spies belong to the type, so run the body in `withFreshSpies`. Call `verify()` on a static spy inside that body: a teardown block runs after it, and sees the spies every test shares.

```swift
func testReadsTheVersion() async throws {
    try await AppVersionSpy.withFreshSpies {
        AppVersionSpy.currentSpy.willReturn(8)

        XCTAssertEqual(AppVersionSpy.current(), 8)
    }
}
```

### Verify a stub server

A `StubServer` made inside the test function reports its problems when the function ends, as in Swift Testing. One kept in a property of the test case never does: XCTest keeps every test case until the whole run ends. Verify the server in a teardown block and it reports wherever you keep it:

```swift
func testShowsTheForecast() async throws {
    let server = StubServer()
    addTeardownBlock { server.verify() }
    server.route(.get, "/forecast")
        .willReturn(StubResponse(status: 200))

    let status = try await Station(session: server.session()).status()

    XCTAssertEqual(status, 200)
}
```

### Where a problem shows

Every problem fails the test once, on every Swift version. Where it shows depends on the version:

| Swift | Where the failure points |
|---|---|
| 6.4 and later | The test's own line |
| 6.2 and 6.3 | A line inside Understudy. The message ends with the test's file and line, such as `(CheckoutTests.swift:12:45)` |

- **`verify()` also gives its problems back.** An `XCTAssertEqual(payments.chargeSpy.verify(), [])` therefore reports each of them twice. Call `verify()` alone.
- **With `continueAfterFailure = false`**, a test on an Apple platform stops at the first problem, as it does at any other failure, so the next ones aren't shown. After an `async` test that fails this way, XCTest runs none of the tests left, whatever reported the failure, so leave the setting at `true` in `async` tests.
- **From Swift 6.4 on, a project can turn these reports off.** With `SWIFT_TESTING_XCTEST_INTEROP_MODE` set to `none` in the environment, XCTest hears nothing from Swift Testing, and an XCTest test with a problem passes.

## See Also

- <doc:CheckThatAMockWasUsed>
- <doc:GiveEachTestItsOwnStaticSpies>
- <doc:SetUpUnderstudy>

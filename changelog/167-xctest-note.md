### Changed

- Docs: [Check that a mock was used](https://understudy.yousefmohamed.com/documentation/understudy/checkthatamockwasused/) and [Set up Understudy](https://understudy.yousefmohamed.com/documentation/understudy/setupunderstudy/) say that before Swift 6.4 an XCTest test doesn't fail on `verify()` alone, and show the line that fails it on every version: `XCTAssertEqual(payments.chargeSpy.verify(), [])`. A test now runs the example in *Decode and serve recorded JSON* that answers a request with a fixture.

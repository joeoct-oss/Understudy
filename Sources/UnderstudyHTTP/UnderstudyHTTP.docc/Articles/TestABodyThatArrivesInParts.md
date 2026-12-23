# Test a body that arrives in parts

Send a body one part at a time and check what your code did with each part before the next one arrives.

## Overview

Server-sent events, a list of JSON lines and a live feed all reach the code while the body is still open. Script the parts up front when only the result matters, or send them from the test when each step does.

### Script the parts up front

`.parts(_:)`, `.lines(_:)` and `.serverSentEvents(_:)` answer with the parts in order:

```swift
let priceLines = ["10", "12"]
server.route(.get, "/prices")
    .willReturn(.lines(priceLines))
```

Add `.failing(with: URLError(.networkConnectionLost))` to drop the connection after them.

### Send each part from the test

This ticker publishes a price as each line arrives. It reads through a delegate, since `bytes(for:)` doesn't exist on Linux:

```swift
// `@unchecked Sendable`, as `lock` guards `unfinishedLine`.
final class PriceTicker: NSObject, URLSessionDataDelegate,
    @unchecked Sendable
{
    let prices: AsyncThrowingStream<Int, any Error>
    private let newPrice: AsyncThrowingStream<Int, any Error>.Continuation
    private let lock: NSLock
    // `var` because each part adds to it, and a finished line leaves it.
    private var unfinishedLine: Data

    override init() {
        lock = NSLock()
        unfinishedLine = Data()
        (prices, newPrice) = AsyncThrowingStream.makeStream()
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive data: Data
    ) {
        for price in finishedPrices(adding: data) {
            newPrice.yield(price)
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: (any Error)?
    ) {
        newPrice.finish(throwing: error)
    }

    // A part can end in the middle of a line, so the rest of that
    // line waits here for the next part.
    private func finishedPrices(adding part: Data) -> [Int] {
        lock.lock()
        defer {
            lock.unlock()
        }
        unfinishedLine.append(part)
        let newline = UInt8(ascii: "\n")
        let lines = unfinishedLine.split(
            separator: newline,
            omittingEmptySubsequences: false
        )
        unfinishedLine = Data(lines.last ?? Data())
        return lines.dropLast().compactMap { line in
            String(bytes: line, encoding: .utf8).flatMap(Int.init)
        }
    }
}
```

Answer the route with a ``StubBodyStream``, and start the request:

```swift
let priceStream = StubBodyStream()
server.route(.get, "/prices")
    .willReturn(.stream(priceStream))
let ticker = PriceTicker()
let session = URLSession(
    configuration: server.configuration(),
    delegate: ticker,
    delegateQueue: nil
)
defer {
    session.invalidateAndCancel()
}
session.dataTask(with: pricesAddress).resume()
```

Then send a part, check what the ticker did, and send the next. The second price arrives in two parts, as a real connection may cut it:

```swift
try await priceStream.send(line: "10", within: 10)
#expect(try await prices.next() == 10)

try await priceStream.send(Data("1".utf8), within: 10)
try await priceStream.send(line: "2", within: 10)
#expect(try await prices.next() == 12)

priceStream.fail(with: URLError(.networkConnectionLost))
```

`pricesAddress` is the address the app asks, and `prices` is the iterator of `ticker.prices`. Waiting for the next price is what makes the test safe: a `send` returns once the session has the part, not once your code has read it.

### What a stream promises

- ``StubBodyStream/finish()`` ends the body, and ``StubBodyStream/fail(with:)`` drops the connection.
- A `send` waits up to a second, or the time `within:` gives, for a request to take its part. It throws ``StubPartNotSent`` when none does, or when the body already ended.
- Once the code under test cancels its request, a `send` throws `CancellationError`.
- One stream answers one request.

### Pace the parts

`.paced(every:)` waits before each part on the server's clock, so a test with a `TestClock` moves through a slow body in no real time:

```swift
let priceLines = ["10", "12"]
let clock = TestClock()
let server = StubServer(clock: clock)
let pricesRoute = server.route(.get, "/prices")
pricesRoute.willReturn(
    .lines(priceLines).paced(every: .seconds(30))
)
```

[Test retries and timeouts](https://understudy.yousefmohamed.com/documentation/understudy/testretriesandtimeouts/) moves the same clock past a timeout.

## See Also

- ``StubBodyStream``
- ``StubResponse/parts(_:status:headers:)``
- <doc:WhatDiffersByPlatform>

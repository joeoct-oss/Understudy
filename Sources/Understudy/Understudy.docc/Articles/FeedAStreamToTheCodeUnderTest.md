# Feed a stream to the code under test

Hand a price ticker one value at a time, end its stream when you choose, and know when it is listening.

## Overview

Code that shows live data reads an `AsyncStream` and reacts to each value as it comes. A stream built up front gives it every value at once, so a test can't check what happens between two of them. For a requirement that returns an `AsyncStream` or an `AsyncThrowingStream`, ``GenerateSpies()`` writes a spy whose stream the test feeds, one value at a time.

Here is a service that gives prices as they change, and the ticker that shows them:

```swift
@GenerateSpies
protocol PriceService: Sendable {
    func prices(for symbol: String) -> AsyncStream<Int>
    func trades() -> AsyncThrowingStream<Int, any Error>
}
```

```swift
@MainActor
final class PriceTicker {
    // `var` because each price is added as it comes.
    private(set) var shown: [Int]
    // `var` because it is live only while it reads.
    private(set) var isLive: Bool
    // `var` because a failed stream sets it.
    private(set) var message: String?
    private let service: any PriceService

    init(service: any PriceService) {
        shown = []
        isLive = false
        self.service = service
    }

    func watchPrices(of symbol: String) async {
        isLive = true
        for await price in service.prices(for: symbol) {
            shown.append(price)
        }
        isLive = false
    }

    func watchTrades() async {
        do {
            for try await trade in service.trades() {
                shown.append(trade)
            }
        } catch {
            message = "Trades are offline"
        }
    }
}
```

### Feed values one at a time

Next to `pricesSpy`, the double has `pricesFeeds`, which holds one ``StreamFeed`` for each call. Wait for the call, take its feed, then yield values and finish:

```swift
let service = PriceServiceSpy()
let ticker = PriceTicker(service: service)
let watching = Task { await ticker.watchPrices(of: "ACME") }

let symbol = await service.pricesSpy.nextCall()
let feed = try #require(service.pricesFeeds.last)
feed.yield(10)
feed.yield(11)
feed.finish()
await watching.value

let expected = [10, 11]
#expect(symbol == "ACME")
#expect(ticker.shown == expected)
```

A call's feed is in the list as soon as `nextCall()` returns. With more than one call, `pricesFeeds.all` holds the feeds in the order of the calls that got one.

`yield(_:)` returns at once, and a value yielded before the code listens waits for it. So a test that checks what one value did waits for the reaction itself, such as a call the code makes on another spy.

### Wait until the code is listening

`untilListening()` returns once the code under test has asked its stream for a first value. It waits up to a second, or the time `within:` gives, and then throws ``StreamNotListenedTo``:

```swift
let service = PriceServiceSpy()
let ticker = PriceTicker(service: service)
let watching = Task { await ticker.watchPrices(of: "ACME") }
_ = await service.pricesSpy.nextCall()
let feed = try #require(service.pricesFeeds.last)

try await feed.untilListening()
#expect(ticker.isLive)

feed.finish()
await watching.value
#expect(!ticker.isLive)
```

### End a stream with an error

A requirement that returns an `AsyncThrowingStream` gets a ``ThrowingStreamFeed``, which can also end with an error:

```swift
enum PriceError: Error {
    case offline
}
```

```swift
let service = PriceServiceSpy()
let ticker = PriceTicker(service: service)
let watching = Task { await ticker.watchTrades() }
_ = await service.tradesSpy.nextCall()

let feed = try #require(service.tradesFeeds.last)
feed.yield(5)
feed.finish(throwing: PriceError.offline)
await watching.value

let expected = [5]
#expect(ticker.shown == expected)
#expect(ticker.message == "Trades are offline")
```

### What to know about feeds

- **Your own stream still wins.** A stream passed to the double's initializer, `PriceServiceSpy(prices: stream)`, or scripted with `willReturn(_:)`, is what the calls get, and those calls add no feed, held ones too: `last` is then an earlier call's feed, or `nil`. A double in front of a working fake, <doc:SpyOnAWorkingFake>, gives the fake's stream, and those calls add no feed either, held ones too: `resumeWithScriptedAnswer()` then sends the call on to the fake. A `static` requirement has no place in the initializer, so script its stream, or send its calls to a working type with `forwardStatics(to:)`. With no working fake, a held call with no stream of yours has its feed from the start: `resumeWithScriptedAnswer()` answers with that feed's stream, and `resume(returning:)` with a stream of yours leaves the feed unused.
- **Finish each feed.** A stream left open keeps its reader waiting. ``Spy/reset()`` finishes the spy's feeds and forgets them, and `.verifiesMocks` finishes the feeds of the test's calls when it ends. It can't see a call from a detached task to a spy made outside the test, such as a static one: `.freshSpies(_:)` doesn't reach a detached task either, so the call goes to the shared spy. Finish that feed yourself, or make the call from a task that keeps the test's context, such as a child task or `Task { }`. See <doc:CheckThatAMockWasUsed>.
- **A static requirement's feeds are shared.** Every test that uses the double reads the same list, and a `reset()` in one test ends the streams another still reads, so give each test its own with `.freshSpies(_:)` or `withFreshSpies`. See <doc:GiveEachTestItsOwnStaticSpies>.
- **One reader for each stream.** As with any `AsyncStream`, two loops over one stream share its values, and cancelling the task that reads ends the stream.
- **No limit on waiting values.** A feed keeps every value nobody has read yet, as an `AsyncStream` does by default.
- **Which requirements get feeds.** Functions and subscripts that return `AsyncStream<Element>` or `AsyncThrowingStream<Element, any Error>`, written that way: the macro can't see through a `typealias`. It can't tell a type of your own named `AsyncStream` from Swift's either: write yours with its module, such as `Market.AsyncStream<Int>`, and its spy takes the stream as before. An optional stream still starts as `nil`.
- **Everything else takes a feed by hand.** For a property, an optional stream or `any AsyncSequence<Element, Failure>`, make a ``StreamFeed`` in the test and pass its `stream` as the answer.

## See Also

- ``StreamFeed``
- ``ThrowingStreamFeed``
- ``StreamFeeds``
- <doc:TestCodeThatWaits>
- <doc:WriteASpyByHand>

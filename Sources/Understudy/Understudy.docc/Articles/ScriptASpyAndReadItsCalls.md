# Script a spy and read its calls

Read what your code called a double with, choose what each call answers, and start a step of the test afresh.

## Overview

Put ``GenerateSpies()`` on a class that conforms to your protocol and ``Spied()`` on each function, with no body. The macro writes the function's body and a spy named after it, such as `productSpy` for `product(id:)`:

```swift
@GenerateSpies
final class SpyCatalog: Catalog {
    @Spied func product(id productID: Int) -> Product?
}
```

Because the class conforms to your protocol, the compiler keeps the double in step with the real thing.

### Read the calls

Each spy keeps every call, in order:

```swift
_ = catalog.product(id: 7)
_ = catalog.product(id: 9)

let expectedIDs = [7, 9]
#expect(catalog.productSpy.calls == expectedIDs)
#expect(catalog.productSpy.callCount == 2)
#expect(catalog.productSpy.lastCall == 9)
#expect(catalog.productSpy.wasCalled)
```

A function with several parameters records them as a labelled tuple, so `search(for query: String, limit: Int)` gives `searchSpy.lastCall?.query` and `searchSpy.lastCall?.limit`:

```swift
_ = finder.search(for: "lamp", limit: 5)

#expect(finder.searchSpy.lastCall?.query == "lamp")
#expect(finder.searchSpy.lastCall?.limit == 5)
```

Overloads add their labels to the spy's name, such as `removeIdSpy` for `remove(id:)` and `removeNamedSpy` for `remove(named:)`.

### Script answers

Every function answers something from the start, so a double is never called with nothing to answer. `Void` answers `()` and an optional answers `nil`. A string answers `""`, a number `0`, a `Bool` `false`, and an array, dictionary or set answers empty, unless you pass another answer when you make the double. Any other type, such as your own `Product`, has to be passed:

```swift
@GenerateSpies
final class SpyPricing: Pricing {
    @Spied func price(forProduct productID: Int) -> Int
    @Spied func product(id productID: Int) -> Product
}
```

```swift
// price answers 0
let pricing = SpyPricing(product: .apple)
// price answers 10
let pricier = SpyPricing(price: 10, product: .apple)
```

The macro reads the type as you wrote it, so a typealias of `String` has to be passed too. `Swift.String` and the other standard types written with their module get their value like `String` does.

Change the answer at any point in the test:

```swift
// every later call
pricing.priceSpy.willReturn(12)
// the next two calls, then back to 12
pricing.priceSpy.willReturnNext(1, then: 2)
// worked out from the input
pricing.priceSpy.willAnswer { productID in
    productID * 100
}

// a function that throws
loader.loadSpy.willThrow(LoadError.offline)
loader.loadSpy.willGiveNext(
    .failure(LoadError.offline),
    then: .success("ok")
)
```

`willReturn`, `willAnswer`, `willAnswerChanging` and `willThrow` set the standing answer and drop any answers still queued or scripted by argument, so the `willAnswer` above answers every later call, `300` for product `3`. `willReturnNext` and `willGiveNext` replace any answers still queued with new ones for the next calls, once each, then go back to the standing answer. A call that an answer by argument matches gets that answer instead and leaves the queue as it is. See <doc:ScriptAnswersByArgument>.

### Answer with a value the test awaits

The spy of an `async` function takes an answer that awaits, such as one that reads an actor the test keeps its values in:

```swift
profile.nameSpy.willAnswer { [accounts] userID in
    await accounts.name(of: userID)
}

let greeting = await welcome.greeting(for: 7)

#expect(greeting == "Hello, Ana")
```

It is a standing answer, like any other `willAnswer`. When the test holds the call, the answer starts once the test resumes the call with `resumeWithScriptedAnswer()`, and never runs when the test resumes it with another answer. The spy of a function that isn't `async` can't wait: with an answer that awaits, the call stops the test with a message that says so.

### Change an inout argument

A spy records an `inout` argument as it was before the call. `willAnswerChanging(_:)` scripts an answer that changes it, as the real function would:

```swift
@GenerateSpies
final class SpyNormalizer: Normalizer {
    @Spied func normalize(_ text: inout String)
    @Spied func trim(_ text: inout String, to length: Int) -> Bool
}
```

```swift
normalizer.normalizeSpy.willAnswerChanging { text in
    text = text.lowercased()
}

let title = draft.save(title: "Hello")

let expectedTitles = ["Hello"]
#expect(title == "hello")
#expect(normalizer.normalizeSpy.calls == expectedTitles)
```

With several parameters, the answer changes the labelled tuple the spy records, and only its `inout` arguments reach the caller:

```swift
normalizer.trimSpy.willAnswerChanging { input in
    input.text = String(input.text.prefix(input.length))
    return true
}
```

It is a standing answer, like `willAnswer`. Every other answer, `willReturn` or an answer by argument, leaves the argument as it was passed. What an answer changed stays changed when it then throws, and when the test resumes a held call with another answer. A generic argument is recorded as `any` of its constraint, so the answer may set any value of that type; one that isn't the caller's type stops the test with a message that names the spy and both types.

### Read an autoclosure's value

A spy evaluates an `@autoclosure` argument once, when it is called, and records its value like any other argument:

```swift
@GenerateSpies
final class SpyLog: Log {
    @Spied func debug(_ message: @autoclosure () -> String)
}
```

```swift
importer.importFile(named: "prices.csv")

let expectedMessages = ["Importing prices.csv"]
#expect(log.debugSpy.calls == expectedMessages)
```

So the closure runs, side effects included, even where the real function would skip it, such as a log call below the current log level. To test that your code leaves the work out, write that double by hand. When evaluating a closure throws, its error reaches the caller and the spy records nothing.

### Typed throws

A function that throws one error type, such as `throws(AuthError)`, works like any function that throws. Script its error the same way:

```swift
@GenerateSpies
final class SpyAuth: AuthService {
    @Spied func signIn(
        email: String,
        password: String
    ) async throws(AuthError) -> Account
}
```

```swift
// the caller catches an AuthError
auth.signInSpy.willThrow(AuthError.wrongPassword)
```

``ThrowingSpy/willThrow(_:)`` takes any error, so the type is checked when the test runs: an error of another type stops the test with a message that names the spy and both types.

### Reset

`reset()` forgets what happened so far (the calls, a property's gets and sets, where `nextCall()` was, and the expectations) and keeps the scripted answers. A spy made with ``Spy/init(returning:feeding:)`` also ends the streams it gave out and forgets their feeds. Use it to check one step of a test at a time:

```swift
checkout.addItem(.apple)
analytics.trackSpy.reset()

checkout.complete()

let expectedEvents = ["checkout"]
#expect(analytics.trackSpy.calls == expectedEvents)
```

A ``CallOrder`` keeps the names it has; make a new one for the next step.

## See Also

- <doc:ScriptAnswersByArgument>
- <doc:DoublePropertiesAndSubscripts>
- <doc:CheckThatAMockWasUsed>
- <doc:WhatTheMacrosRefuse>
- ``Spy``
- ``ThrowingSpy``

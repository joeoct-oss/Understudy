# Write a spy by hand

Use the spies the macros use, for a double the macros don't write.

## Overview

The macros write calls to ``Spy``, ``ThrowingSpy`` and ``PropertySpy``. Use them yourself for anything the macros don't cover, such as a requirement they refuse:

```swift
final class SpyCatalog: Catalog {
    let productSpy: Spy<Int, Product?>

    init() {
        productSpy = Spy<Int, Product?>(returning: nil)
    }

    func product(id productID: Int) -> Product? {
        productSpy(productID)
    }
}
```

The spy records each call and answers as a macro's would, so a test scripts and reads it the same way. See <doc:ScriptASpyAndReadItsCalls>.

- ``ThrowingSpy`` does the same for functions that throw.
- In an `async` function, call `await productSpy.respond(to: productID)`, so the test can hold the call and script an answer that awaits. See <doc:TestCodeThatWaits>.
- For an `inout` parameter, call `normalizeSpy(changing: &text)`, or `await normalizeSpy.respond(toChanging: &text)` in an `async` function, so an answer scripted with ``Spy/willAnswerChanging(_:)`` changes it. See <doc:ScriptASpyAndReadItsCalls>.
- For a function that returns an `AsyncStream` or an `AsyncThrowingStream`, hold a ``StreamFeeds`` next to the spy and create the spy with ``Spy/init(returning:feeding:)``. Each call then gets a stream of its own, and the test yields its values and ends it through the call's ``StreamFeed`` or ``ThrowingStreamFeed``.
- For a property, use the ``Recorded`` property wrapper. See <doc:DoublePropertiesAndSubscripts>.

All three spies work under Swift 6 strict concurrency, in main-actor and `Sendable` doubles alike.

## See Also

- <doc:WhatTheMacrosRefuse>

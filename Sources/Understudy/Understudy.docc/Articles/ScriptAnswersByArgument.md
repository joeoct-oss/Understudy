# Script answers by argument

Give a spy an answer for the calls with one argument, or for the arguments a condition accepts, instead of writing a closure that looks the argument up.

## Overview

A stub that looks things up, such as a catalog that finds a product by its id, is one answer per argument. Script each one on the spy:

```swift
catalog.productSpy.willReturn(.lamp, for: 1)
catalog.productSpy.willReturn(
    .chair,
    when: { productID in productID > 100 }
)

#expect(catalog.product(id: 1) == .lamp)
#expect(catalog.product(id: 101) == .chair)
#expect(catalog.product(id: 2) == nil)
```

`for:` matches an `Equatable` input; `when:` takes a condition. A call none of them matches gets the spy's other answers, so the third call gets the standing answer, `nil`.

### Throw for some arguments

A throwing spy throws by argument the same way, and returns for the rest:

```swift
auth.signInSpy.willThrow(
    AuthError.locked,
    for: "blocked"
)
auth.signInSpy.willReturn(
    "guest",
    when: { userName in userName.isEmpty }
)

#expect(throws: AuthError.locked) {
    try auth.signIn(userName: "blocked")
}
#expect(try auth.signIn(userName: "") == "guest")
```

### Several parameters

A function with several parameters records a labelled tuple, which isn't `Equatable`, so it uses `when:` and reads each parameter by its label:

```swift
orders.placeSpy.willReturn(
    .paid,
    when: { order in
        order.productID == 7 && order.express
    }
)

let express = orders.place(productID: 7, express: true)
#expect(express == .paid)
let standard = orders.place(productID: 7, express: false)
#expect(standard == .pending)
```

### Which answer a call gets

A call gets the newest answer by argument that matches it. A call none matches gets the next answer from `willReturnNext` or `willGiveNext`, then the standing answer. `willReturn(_:)`, `willThrow(_:)`, `willAnswer(_:)` and `willAnswerChanging(_:)` answer every later call, so they drop the answers by argument scripted before them: script the default first and the exceptions after it.

```swift
catalog.productSpy.willReturn(.chair)
catalog.productSpy.willReturn(.lamp, for: 1)

#expect(catalog.product(id: 1) == .lamp)
#expect(catalog.product(id: 2) == .chair)
```

Queued answers go, in order, to the calls no answer by argument names, and a call answered by argument leaves the queue as it is. `reset()` keeps the answers by argument, and a held call resumed with `resumeWithScriptedAnswer()` gets the one that matches it.

A `when:` condition runs outside the spy's lock, before the call is recorded, so it may read the spy. It sees the calls recorded by the time it runs, which may miss a call made at the same time on another thread. Expectations take their condition as `where:` instead. See <doc:CheckThatAMockWasUsed>.

## See Also

- <doc:ScriptASpyAndReadItsCalls>
- ``Spy/willReturn(_:for:)``
- ``Spy/willReturn(_:when:)``
- ``ThrowingSpy/willThrow(_:for:)``
- ``ThrowingSpy/willThrow(_:when:)``

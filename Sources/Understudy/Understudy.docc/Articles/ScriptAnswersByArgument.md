# Script answers by argument

Give a spy an answer for the calls with one argument, or for the arguments a condition accepts, instead of writing a closure that looks the argument up.

## Overview

A stub that looks things up, such as a catalog that finds a product by its id, is one answer per argument. Script each one on the spy:

```swift
catalog.productSpy.willReturn(.lamp, for: 1)
catalog.productSpy.willReturn(.chair, when: { productID in productID > 100 })

#expect(catalog.product(id: 1) == .lamp)
#expect(catalog.product(id: 101) == .chair)
#expect(catalog.product(id: 2) == nil)
```

`for:` matches an `Equatable` input; `when:` takes a condition. A call none of them matches gets the spy's other answers, so the third call gets the standing answer, `nil`.

### Throw for some arguments

A throwing spy throws by argument the same way, and returns for the rest:

```swift
auth.signInSpy.willThrow(AuthError.locked, for: "blocked")
auth.signInSpy.willReturn("guest", when: { userName in userName.isEmpty })

#expect(throws: AuthError.locked) {
    try auth.signIn(userName: "blocked")
}
#expect(try auth.signIn(userName: "") == "guest")
```

### Several parameters

A function with several parameters records a labelled tuple, which isn't `Equatable`, so it uses `when:` and reads each parameter by its label:

```swift
orders.placeSpy.willReturn(.paid, when: { order in order.productID == 7 && order.express })

#expect(orders.place(productID: 7, express: true) == .paid)
#expect(orders.place(productID: 7, express: false) == .pending)
```

### Which answer a call gets

The newest answer by argument that matches a call wins. A call none matches gets the next queued answer, from `willReturnNext` or `willGiveNext`, and then the standing answer. An answer for every later call, `willReturn(_:)`, `willThrow(_:)` or `willAnswer(_:)`, drops the answers by argument scripted before it, so script the default first and the exceptions after it:

```swift
catalog.productSpy.willReturn(.chair)
catalog.productSpy.willReturn(.lamp, for: 1)

#expect(catalog.product(id: 1) == .lamp)
#expect(catalog.product(id: 2) == .chair)
```

## Where the rules live

- [Script answers](https://github.com/joeoct-oss/Understudy#script-answers) in the README, with how answers by argument meet queued answers, `reset()` and held calls.
- ``Spy/willReturn(_:for:)``, ``Spy/willReturn(_:when:)``, ``ThrowingSpy/willThrow(_:for:)`` and ``ThrowingSpy/willThrow(_:when:)``.

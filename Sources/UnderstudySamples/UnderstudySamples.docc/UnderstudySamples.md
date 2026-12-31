# ``UnderstudySamples``

Complete sample values for your structs, classes and enums, written for you.

## Overview

A test usually cares about one or two properties of a value, yet has to pass every one of them to build it. Mark a struct with ``Sample()``, and the macro writes `static func sample(...)` on it (an enum gets one too, below). For a struct with no `init` of its own, that is one parameter for each property, each with a default, so the test names only the values it is about. ``SampleDefault(_:)`` gives one property a default of your own.

```swift
@Sample
struct Product {
    let id: UUID
    let name: String
    let price: Decimal
    @SampleDefault("EGP") let currency: String
}
```

A test then names only the price:

```swift
let freeProduct = Product.sample(price: 0)
let products = Product.samples(3)

#expect(freeProduct.currency == "EGP")
#expect(products.last?.name == "Product 3")
```

A struct that declares its own `init` has no memberwise initializer, so its `sample(...)` calls that `init`, with one parameter for each of the `init`'s parameters and the `init`'s own defaults kept. When it declares several, mark the one to call with ``SampleInit()``. A class works the same way, and one that declares no `init` but gives every stored property a value gets a `sample()` that calls its implicit `init()`. A class's sample returns the class's own type, so a class that can be subclassed needs no `required init`, and a `@MainActor` class's sample is called from a `@MainActor` test.

```swift
@Sample
final class Cart {
    let owner: String
    let limit: Int

    @SampleInit
    init(owner: String, limit: Int = 10) {
        self.owner = owner
        self.limit = limit
    }

    convenience init(guest number: Int) {
        self.init(owner: "Guest \(number)", limit: 1)
    }
}
```

The `limit` the test leaves out is the `init`'s own:

```swift
let cart = Cart.sample(owner: "Ana")

#expect(cart.limit == 10)
```

On an enum, ``Sample()`` writes `static func sample()`, which returns its first case, or the case marked ``SampleCase()``, with a default for each associated value, such as `.paid(receiptNumber: "", amount: 0)`. Marking the case also keeps the sample when the cases are reordered. A struct with an enum property then builds its own sample with no ``SampleDefault(_:)``. A case that holds, or may hold, the enum itself is skipped for the next one. The macro sees only the enum's own code, so a value whose sample builds the enum again some other way, through its own default in the case or its type's own `sample()`, is not caught; the ``Sample()`` page lists these limits.

```swift
@Sample
enum PaymentState: Equatable {
    case pending(since: Date)
    @SampleCase
    case paid(receiptNumber: String, amount: Decimal)
}

@Sample
struct Order {
    let id: UUID
    let payment: PaymentState
}
```

The order's payment is the marked case:

```swift
let order = Order.sample()

let paid = PaymentState.paid(receiptNumber: "", amount: 0)
#expect(order.payment == paid)
```

For a list, `samples(_:)` gives that many complete values whose ids and names differ by their place, such as `Product.samples(3)` with ids ending in 1, 2 and 3 and names "Product 1" to "Product 3". The list is the same on every run, so a failing test repeats exactly.

`UnderstudySamples` knows nothing about spies, so add it to the target that declares the type, even an app target: `sample(...)` and `samples(_:)` are written inside `#if DEBUG`, so a release build carries none of them. The defaults for each type, what differs in a list and the macro's limits are on the ``Sample()`` page. Test doubles are in [Understudy](https://understudy.yousefmohamed.com/documentation/understudy/).

## Topics

### Macros

- ``Sample()``
- ``SampleDefault(_:)``
- ``SampleCase()``
- ``SampleInit()``

# Double generic functions and actors

Spy on a generic function, and write a double that is an actor or runs on a global actor.

## Overview

The macros write the same spies for these as for any other function, with a few rules about what a spy can record and where it can be read.

### Generic functions

A generic function can be ``Spied()`` when each generic parameter is a whole type (`Value`), or sits inside an array, an optional, a dictionary's value or a set (`[Value]`, `Value?`, `[String: Value]`, `Set<Value>`). The spy records the parameter as `any` of its constraints, or `Any`, in the same container, and casts the answer back to the type the caller asks for:

```swift
@GenerateSpies
final class SpyCache: Cache {
    @Spied func value<Value: Decodable>(
        for key: String
    ) -> Value?
}
```

```swift
cache.valueSpy.willReturn(42)
// 42
let count: Int? = cache.value(for: "count")
```

A parameter inside an array is recorded in an array:

```swift
@GenerateSpies
final class SpyTagger: Tagger {
    // tagsSpy records [any Tag]
    @Spied func tags<Tagged: Tag>(
        _ items: [Tagged]
    ) -> [Tagged]
}
```

```swift
let newLabels = [Label.new]
tagger.tagsSpy.willReturn(newLabels)
let labels: [Label] = tagger.tags(newLabels)
```

A set is recorded as `Set<AnyHashable>`, because `any Tag` can't go in a set. An answer of the wrong type stops the test with a message naming the spy and both types.

### Actors

``GenerateSpies()`` works on an actor as on a class. The spies are `nonisolated`, so a test reads them without `await`:

```swift
@GenerateSpies
actor SpyStore: Store {
    @Spied func save(_ item: Item) async throws
}
```

```swift
try await store.save(.apple)
#expect(store.saveSpy.callCount == 1)
```

### Global actors

A class or protocol under a global actor, such as `@MainActor`, works too: a protocol's spy gets the same global actor, and the static spies of either are `nonisolated`, so a test reads them without `await`.

- The macros know a global actor by its name ending in `Actor`; one with another name isn't seen as one.
- They see only a global actor written on the double or protocol itself, outside `#if`: not one it gets from a protocol it conforms to or from a superclass. Write `@MainActor` on such a class.

## See Also

- <doc:GenerateADoubleNextToYourProtocol>
- <doc:WhatTheMacrosRefuse>

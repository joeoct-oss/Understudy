# Double generic functions and actors

Spy on a generic function, and write a double that is an actor or runs on a global actor.

## Overview

The macros write the same spies for these as for any other function, with a few rules about what a spy can record and where it can be read.

### Generic functions

A generic function can be ``Spied()`` when each generic parameter is a whole type (`Value`), or sits inside an array, an optional, a dictionary's value, a set, a `Result`'s success, a tuple or a closure (`[Value]`, `Value?`, `[String: Value]`, `Set<Value>`, `Result<Value, LoadError>`, `(Value, Int)`, `(Value) -> Void`), or inside a mix of them, such as `Result<[Value], LoadError>?`. A set holds only the parameter itself, so `Set<[Value]>` is refused. The spy records the parameter as `any` of its constraints, or `Any`, in the same container, and casts the answer back to the type the caller asks for. A constraint that names another generic parameter, such as `Item: Wrapped<Value>`, is refused where the spy would write it, for a value, a returned or a thrown generic, but not for a set of it, except a set a class's or an actor's ``Spied()`` function returns; <doc:WhatTheMacrosRefuse> lists every shape the macros refuse:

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

A constraint can be a class, `<Item: Record>` with `class Record`: the spy records the object the caller passed, so a test reads its members and compares it with `===`. A macro can't tell a class from a protocol, so a constraint that may be either is recorded as `any Record & Copyable`, which Swift takes for both. Swift converts it to `Record` where a test asks for one, as in `let records: [Record] = archive.putSpy.calls`.

A `Result` is recorded with its success as `any` of the constraint and its error type as written, so a test scripts either one, and the caller gets a `Result` of the type it asks for:

```swift
@GenerateSpies
protocol Archive {
    // openSpy answers Result<any Decodable, ArchiveError>
    func open<Value: Decodable>(
        _ key: String
    ) -> Result<Value, ArchiveError>
}
```

```swift
let archive = ArchiveSpy(open: .success(42))
let count: Result<Int, ArchiveError> = archive.open("count")
#expect(count == .success(42))

archive.openSpy.willReturn(.failure(.locked))
let name: Result<String, ArchiveError> = archive.open("name")
#expect(name == .failure(.locked))
```

A tuple is recorded part by part, under its labels, and only the parts with a generic parameter in them change type:

```swift
@GenerateSpies
protocol Leaderboard {
    // rankSpy records (item: any Hashable, score: Int)
    func rank<Item: Hashable>(
        _ entry: (item: Item, score: Int)
    )
}
```

```swift
leaderboard.rank((item: "Ada", score: 7))
#expect(leaderboard.rankSpy.lastCall?.item as? String == "Ada")
#expect(leaderboard.rankSpy.lastCall?.score == 7)
```

### Completion handlers

A closure over a generic parameter, such as a completion handler, is recorded as a closure over `any` of its constraints. The test calls the recorded one to finish the call, and the caller's closure gets the value as its own type:

```swift
@GenerateSpies
protocol Loader {
    func load<Value: Decodable & Sendable>(
        _ key: String,
        completion: @escaping @Sendable (Result<Value, any Error>) -> Void
    )
}
```

```swift
screen.appear()
let call = try #require(loader.loadSpy.lastCall)
call.completion(.success(Profile(name: "Ada")))
#expect(screen.title == "Ada")
```

A closure called with a value of another type stops the test with a message naming the closure, the spy and both types. The recorded closure keeps `async`, `throws`, `@Sendable` and a global actor, and what the caller's closure gives reaches the test.

- The closure must escape, since the spy keeps it. Mark one that is a parameter of its own `@escaping`, or make it optional. One inside an array, a tuple or another container, a variadic one, and one an `@autoclosure` gives always escape, so they need nothing.
- A `rethrows` function's throwing closures are the exception: its spy leaves them out, as "Functions that rethrow" below says, so they don't have to escape.
- Give the generic parameter of a `@Sendable` closure a `Sendable` constraint, as above. Without it, Swift 6.2 and later can warn in the spy that the closure captures the type `Value.Type`.
- A closure that throws a typed error, `throws(LoadError)`, needs macOS 15, iOS 18, tvOS 18, watchOS 11 or visionOS 2 on Apple's platforms, since the spy stores a value of that closure type. If your tests support older ones, mark the protocol or the class, and its test, `@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)`.
- A function can't return such a closure or take one `inout`: the spy can't turn a closure of the test's back into one of the caller's type.

### Functions that throw a generic error type

A function that throws its own generic parameter, `throws(Failure)` with `<Failure: Error>`, gets a ``ThrowingSpy``, as any throwing function does. Swift needs such a function to take or return its `Failure` somewhere besides the `throws`, usually as a type, `Failure.Type`; the spy records that parameter as `Any.Type`, which any metatype converts to:

```swift
@GenerateSpies
protocol Keychain {
    func secret<Failure: Error>(
        for account: String,
        as failure: Failure.Type
    ) throws(Failure) -> String
}
```

The body throws the scripted error as the type the caller chose:

```swift
keychain.secretSpy.willThrow(KeychainError.locked)
#expect(throws: KeychainError.locked) {
    try keychain.secret(for: "ana", as: KeychainError.self)
}
```

A scripted error of another type stops the test with a message naming the spy, the scripted type and the type the caller chose. A caller that chooses `Never` calls with no `try` and gets the answer, and a scripted error stops the test the same way. A class's `@Spied` form works the same. Swift 6.0 and 6.1 can't declare a protocol requirement that throws its generic parameter, so a protocol like `Keychain` needs Swift 6.2 or later.

### Functions that rethrow

A `rethrows` function throws only what a closure it was given throws. Its spy is a plain ``Spy``: it records every argument that isn't a throwing closure, gives the scripted answer, and never calls the closure, so it never throws:

```swift
@GenerateSpies
protocol Database {
    func transaction(
        named name: String,
        _ work: () throws -> Void
    ) rethrows -> Int
}
```

```swift
database.transactionSpy.willReturn(2)
let changes = database.transaction(named: "import") { }
#expect(changes == 2)
#expect(database.transactionSpy.lastCall == "import")
```

A throwing `@autoclosure` argument is the exception: the spy evaluates it once and records its value, as <doc:ScriptASpyAndReadItsCalls#Read-an-autoclosures-value> shows, and an error it throws reaches the caller.

A spy can't keep a closure that doesn't escape, and doesn't know which arguments to call one with, so `willThrow(_:)` isn't there, and a path the code under test takes only when the closure throws is never reached. A test that needs the closure run writes that function by hand, with a ``Spy`` that still records the call:

```swift
final class RunningDatabase: Database {
    let transactionSpy: Spy<String, Int>

    init() {
        transactionSpy = Spy<String, Int>(returning: 0)
    }

    func transaction(
        named name: String,
        _ work: () throws -> Void
    ) rethrows -> Int {
        let answer = transactionSpy(name)
        try work()
        return answer
    }
}
```

A `rethrows` `init` is still refused, and so is a `rethrows` function whose throwing closure has a type alias for its type, such as `_ body: Body`: the macros read the closure type as written, so write it out, `_ body: () throws -> Void`, and write out every other throwing closure's type too (`(() throws -> Void)?`, `(() throws -> Void)!` and `Optional<() throws -> Void>` all count; the macros read `Optional` by its name, so a type of your own named `Optional` is read as Swift's). Next to one that is written out, a closure behind a name is an ordinary argument to the macros: Swift reports it in the spy when it doesn't escape, and an optional one, such as `then cleanup: Body?`, is recorded like any other argument, so the spy keeps it, though it never calls it. So is one that takes a closure that neither throws nor escapes, such as `after finished: () -> Void`, which its spy would record and so try to keep: mark it `@escaping` or make it optional. A closure that throws `Never` or `Swift.Never`, with or without backticks or parentheses, throws nothing, so it counts as one that doesn't throw: its spy records it when it escapes and refuses it when it doesn't. The macros read `Never` by its name too, so give an error type of your own another name: a closure that throws it would count as one that doesn't throw.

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

# Double properties and subscripts

Record the gets and sets of a property or a subscript, and choose what a get answers.

## Overview

A property or a subscript in your protocol gets a spy too. Each get is recorded and answers what the test scripted, and each set is recorded. A property's set also changes what later gets answer, as a real property would; a subscript's gets and sets go to separate spies, so a set leaves the gets' answer as it was.

### Properties

Mark a `var` with ``SpiedProperty()`` and give it a type. Give it a first value too, or pass one when the double is made. Without either, it starts as `nil`, `""`, `0`, `false` or empty, as a function's answer does, and any other type has to be passed:

```swift
@GenerateSpies
final class SpySession: Session {
    // `var` because the code under test
    // signs a different user in.
    @SpiedProperty var user: String
    // `var` because the code under test sets
    // the token after signing in.
    @SpiedProperty var token: String?
    // `var` because the code under test
    // changes the theme.
    // starts as "light"; the init doesn't ask
    @SpiedProperty var theme: String = "light"
}
```

```swift
let session = SpySession(user: "ana")
session.token = "abc"

let expectedTokens = ["abc"]
#expect(session.tokenSpy.sets == expectedTokens)
// how many times `user` was read
#expect(session.userSpy.getCount == 0)
session.userSpy.willReturn("bo")
```

``SpiedProperty()`` works in a class, a `Sendable` class and an actor.

### Properties in a double written by hand

For a double written by hand, with no macro, use the ``Recorded`` property wrapper. `$user` is its spy:

```swift
// `var` because the code under test
// signs a different user in.
@Recorded var user = "ana"
```

```swift
session.user = "bo"

let expectedUsers = ["bo"]
#expect(session.$user.sets == expectedUsers)
```

``Recorded`` can't go in an actor, where reading `$user` would need `await`, or in a `Sendable` class, which can't hold the wrapper's `var` storage. The macro offers a fix-it to ``SpiedProperty()`` there.

### Subscripts

Swift needs a body for a subscript in a class, so mark its `get`, and its `set` if it has one, with ``Spied()`` and give each an empty body:

```swift
@GenerateSpies
final class SpyList: ItemList {
    subscript(index: Int) -> Item {
        @Spied get { }
        @Spied set { }
    }
}
```

```swift
let list = SpyList(subscript: .apple)
list.subscriptSpy.willReturn(.pear)
list[2] = .plum

// the index of every get
let expectedGets = [0]
let expectedSets = [2]
#expect(list[0] == .pear)
#expect(list.subscriptSpy.calls == expectedGets)
let setIndexes = list.subscriptSetSpy.calls.map(\.index)
#expect(setIndexes == expectedSets)
```

Gets go to `subscriptSpy` and sets to `subscriptSetSpy`, which keeps the index and the `newValue`. A get-only subscript has only `subscriptSpy`. Several indices are kept as a labelled tuple, and overloads add the index names, such as `subscriptRowColumnSpy` for `subscript(row:column:)`.

A subscript whose `get` throws, such as `{ get throws }` in a protocol or `@Spied get throws { }` in a class, gets a ``ThrowingSpy``, scripted like a throwing function's spy: ``ThrowingSpy/willThrow(_:)`` makes the next gets throw, and every get is recorded, whether it answered or threw:

```swift
@GenerateSpies
protocol Preferences: AnyObject {
    subscript(key: String) -> String? { get throws }
}
```

```swift
let preferences = PreferencesSpy()
preferences.subscriptSpy.willThrow(PreferencesError.unavailable)

#expect(throws: PreferencesError.unavailable) {
    try preferences["theme"]
}
preferences.subscriptSpy.expect("theme")
preferences.subscriptSpy.verify()
```

A `get throws(PreferencesError)` rethrows the spy's error as that type, as a function with a typed `throws` does; an error of another type stops the test with a message naming the spy and both types.

An `async` `get`, such as `{ get async }` or `{ get async throws }`, awaits its spy's answer, as an async function does, so a test can hold a get until it resumes it with ``Spy/holdNextCall()``, or wait for one with ``Spy/nextCall(within:)``:

```swift
@GenerateSpies
protocol Outbox: Sendable {
    subscript(folder: String) -> Int { get async }
}
```

```swift
let outbox = OutboxSpy(subscript: 0)
let held = outbox.subscriptSpy.holdNextCall()

let count = Task {
    await outbox["drafts"]
}
#expect(await held.arrived() == "drafts")
held.resume(returning: 4)
#expect(await count.value == 4)
```

An actor protocol's subscript, and one under a global actor such as `@MainActor`, is read through the spy's isolation, as a function is. In a class or an actor, write the effects on the marked `get`: `@Spied get async throws { }`.

``Spied()`` on a `get` or `set` needs Swift 6.4 or later. With an older Swift, use a double next to your protocol, whose subscript requirements are written the same way on every Swift version. See <doc:GenerateADoubleNextToYourProtocol>.

## See Also

- <doc:ScriptASpyAndReadItsCalls>
- ``PropertySpy``

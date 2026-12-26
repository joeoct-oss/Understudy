# Spy on a working fake

Keep a fake that works, record every call to it, and script only the failure a test is about.

## Overview

A fake that works, such as a notebook that keeps its notes in memory, makes a test realistic: what the code saves, it can read back. But a fake can't say how often it was called, and making it fail means writing the failure into it. A spy in front of it does both.

### Next to the protocol

The spy ``GenerateSpies()`` writes for a protocol has a second initializer, `init(forwardingTo:)`, which takes anything that conforms to the protocol:

```swift
@GenerateSpies
protocol Notebook {
    var title: String { get set }

    func add(_ note: String) throws
    func sync() async throws -> Int
}
```

A call the test scripts no answer for goes to the fake, with the caller's own arguments, and the caller gets what the fake answers or throws. Every call is recorded:

```swift
let notebook = MemoryNotebook()
let double = NotebookSpy(forwardingTo: notebook)
let editor = Editor(notebook: double)

// the notebook keeps this note
editor.save("Buy milk")
// only this call fails
double.addSpy.willGiveNext(.failure(NotebookError.full))
editor.save("Call Ana")

let kept = ["Buy milk"]
#expect(notebook.notes == kept)
#expect(editor.message == "The notebook is full")
#expect(double.addSpy.callCount == 2)
```

A function that returns an `AsyncStream` gives the caller the fake's stream, so the call adds no feed to its list, such as `pricesFeeds`: yield values through the fake, or script a ``StreamFeed``'s `stream`.

The spies `GenerateSpiesPlugin` writes have the same initializer. See <doc:GenerateSpiesForProtocolsInOtherModules>.

### On a class of your own

A class double gets the same initializer when it names the protocol its fake conforms to, so a protocol in shipped code stays untouched:

```swift
@GenerateSpies(forwardingTo: (any Notebook).self)
final class SpyNotebook: Notebook {
    @SpiedProperty var title: String

    @Spied func add(_ note: String) throws
    @Spied func sync() async throws -> Int
}
```

```swift
let notebook = MemoryNotebook()
let double = SpyNotebook(forwardingTo: notebook)
```

The class may conform to other protocols too: only the calls of the one it names can reach the fake, so spy on the others in a double of their own. An actor can't name one.

The macro doesn't see the protocol, so give a subscript a `@Spied set` only when the protocol's subscript has a `set`: with a get-only one, Swift says the generated code can't assign through it. The test scripts what such a subscript answers through its spy, `double.subscriptSpy.willReturn(...)`.

### What comes before the fake

Every answer you script does: a standing one, a queued one, one by argument, or the one you resume a held call with. A held call resumed with its scripted answer gets the one you scripted for it, and reaches the fake then if there is none. A standing answer stays until `willForward()` sends the calls to the fake again, and `reset()` forgets the calls and changes no answer:

```swift
double.addSpy.willThrow(NotebookError.full)
#expect(throws: NotebookError.full) {
    try double.add("Buy milk")
}

double.addSpy.willForward()
try double.add("Buy milk")
#expect(notebook.notes.count == 1)
```

A property and a subscript go to the fake too: a get reads its value, and a set writes it. A property has one spy, so once the test scripts a value with `willReturn(_:)`, sets stay with the spy as well. A subscript has one spy for its gets and one for its sets, so a set still writes the fake until the test scripts the second: `double.subscriptPositionSetSpy.willReturn(())`.

### Protocols that inherit others

The child's spy takes the fake, then each parent's spy, as its usual initializer does. Give the same fake to both:

```swift
@GenerateSpies
protocol Lamp {
    func isOn() -> Bool
}

@GenerateSpies
protocol Dimmer: Lamp {
    func dim(to level: Int)
}
```

```swift
let lamp = MemoryDimmer()
let double = DimmerSpy(forwardingTo: lamp, lamp: LampSpy(forwardingTo: lamp))

double.dim(to: 4)
#expect(double.isOn())
```

### What the fake never gets

Some requirements can't be passed on. Their spies answer as usual, and `init(forwardingTo:)` takes the first answer of each one that needs it, as in `CounterSpy(forwardingTo: counter, total: 7)`:

- A static requirement.
- A function with a variadic parameter, `_ numbers: Int...`, which Swift hands the spy as an array it can't spread again.
- A function with an `@autoclosure @Sendable` parameter.
- A property whose `get` is `async` or throws, or that has an attribute, such as `@available`, and a property or a subscript with a `mutating` or `nonmutating` accessor.
- In a class that names a protocol with associated types, such as `(any Repository<Item>).self`, a property.
- In a protocol on a global actor, a requirement marked `nonisolated` or on another actor, and the `id` of `Identifiable`. An attribute the macro doesn't know counts as an actor there, since it reads names, not types.

Some protocols get no `init(forwardingTo:)`:

- An actor protocol, and a protocol that declares an `init`.
- A protocol with an associated type that isn't among its primary ones and that no `where` clause fixes: write `protocol Repository<Item>` for `RepositorySpy<Product>(forwardingTo: fake)`.
- A protocol with no requirement of its own that can be passed on.

When a property or a subscript with a `set` goes to the fake, or any `@SpiedProperty` of a class double does, the fake must be a class: a set would change only the spy's copy of a struct. The spy calls the fake wherever the code under test calls the spy, so a fake that isn't safe to call from two tasks at once isn't safe behind a spy either. The spy records a call, then makes it, so two calls made at the same time can reach the fake in the other order than the spy recorded them.

For any other double, write the spies by hand: <doc:WriteASpyByHand> shows a double in front of a fake.

## See Also

- <doc:GenerateADoubleNextToYourProtocol>
- <doc:ScriptASpyAndReadItsCalls>
- <doc:WriteASpyByHand>

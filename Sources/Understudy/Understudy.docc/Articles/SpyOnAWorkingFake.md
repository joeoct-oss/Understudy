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

### On a class or an actor of your own

A class double gets the same initializer for the members it doesn't declare `static` when it names the protocol its fake conforms to, so a protocol in shipped code stays untouched. Its static functions go to a type instead, as *Static members* below shows:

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

The class may conform to other protocols too: only the calls of the one it names can reach the fake, so spy on the others in a double of their own. An actor of your own can name one too, as "In front of an actor" below shows.

The macro doesn't see the protocol, so give a subscript a `@Spied set` only when the protocol's subscript has a `set`: with a get-only one, Swift says the generated code can't assign through it. The test scripts what such a subscript answers through its spy, `double.subscriptSpy.willReturn(...)`.

### In front of an actor

The spy of an actor protocol takes a fake too, which is an actor, since nothing else conforms to the protocol:

```swift
@GenerateSpies
protocol NoteStore: Actor {
    func save(_ note: String) throws
    func notes() -> [String]
}
```

```swift
let store = MemoryNoteStore()
let double = NoteStoreSpy(forwardingTo: store)
let drafts = Drafts(store: double)

// the store keeps this note
await drafts.save("Buy milk")
// only this call fails
double.saveSpy.willGiveNext(.failure(NoteStoreError.full))
await drafts.save("Call Ana")

let kept = ["Buy milk"]
#expect(await store.notes() == kept)
// read without await
#expect(double.saveSpy.callCount == 2)
```

A requirement that isn't `async`, such as `save` above, leaves the spy no place to wait for another actor. So the spy runs where its fake runs: its `unownedExecutor` is the fake's. Its calls and the ones a test makes straight to the fake never run at once, and a fake that runs on the main actor's executor takes its spy there. A spy with no fake runs on an executor of its own, and so does one whose passed-on requirements are all `async` or `nonisolated`.

An actor double of your own names the protocol, as a class does:

```swift
@GenerateSpies(forwardingTo: (any NoteStore).self)
actor SpyNoteStore: NoteStore {
    @Spied func save(_ note: String) throws
    @Spied func notes() -> [String]
}
```

```swift
let store = MemoryNoteStore()
let double = SpyNoteStore(forwardingTo: store)
```

The protocol may also be an ordinary one whose requirements are `async`. The double then awaits its fake, which must be `Sendable`, as an actor always is. The macro doesn't see the protocol, so on an actor:

- Write each requirement as the protocol does, `async` included. Swift lets a function that isn't `async` stand in for an `async` one, but the code the macro writes for it then calls the fake with no `await`, and doesn't build.
- A `@SpiedProperty` stays with the double, which answers what the test scripts.
- A protocol named with its associated types, such as `(any Repository<Item>).self`, must inherit `Actor` or `Sendable`.
- Don't declare `unownedExecutor` on a double with a passed-on requirement that isn't `async` or `nonisolated`: it runs where its fake runs, so the macro writes that property. Any other double keeps its own executor and may name one.

An actor's spy keeps a few more requirements than others do: "What the fake never gets" below lists them.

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

A property and a subscript go to the fake too, but for an actor double's `@SpiedProperty`, which stays with the double: a get reads its value, and a set writes it. A property has one spy, so once the test scripts a value with `willReturn(_:)`, sets stay with the spy as well. A subscript has one spy for its gets and one for its sets, so a set still writes the fake until the test scripts the second: `double.subscriptPositionSetSpy.willReturn(())`.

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

### Static members

`init(forwardingTo:)` leaves a protocol's static requirements alone, since an instance can't answer them. The spy of a protocol that has some takes a type for them, with `forwardStatics(to:)`:

```swift
@GenerateSpies
protocol FeatureFlags {
    static func isEnabled(_ flag: String) -> Bool
}
```

```swift
try await FeatureFlagsSpy.withFreshSpies {
    // the shipped flags, in this test only
    FeatureFlagsSpy.forwardStatics(to: LiveFeatureFlags.self)
    FeatureFlagsSpy.isEnabledSpy.willReturn(true, for: "new-editor")

    let screen = EditorScreen(flags: FeatureFlagsSpy.self)

    #expect(screen.usesNewEditor)
    #expect(!screen.showsRuler)
    #expect(FeatureFlagsSpy.isEnabledSpy.callCount == 2)
}
```

The rules are the ones above: an answer the test scripts comes first, and `willForward()` on a static spy goes back to the type. `forwardStatics(to:)` drops the answers scripted before it for each spy it passes on, so call it first. Calling it again changes the type.

- **Call it inside `withFreshSpies`**, so it changes the current test's spies only. Outside, every test shares them. A task that leaves the test sees the shared ones too: <doc:GiveEachTestItsOwnStaticSpies> lists these limits.
- **Forward to a type whose static members keep no state**, or run such tests one at a time. A `static var` of the type is one for every test, whatever the spies do.
- **A protocol that inherits others:** each spy forwards the static requirements of its own protocol. Give the type to the child's spy and to the parent's, inside both `withFreshSpies`:

```swift
try await LampSwitchSpy.withFreshSpies {
    try await DimmerSwitchSpy.withFreshSpies {
        LampSwitchSpy.forwardStatics(to: WallSwitch.self)
        DimmerSwitchSpy.forwardStatics(to: WallSwitch.self)

        #expect(DimmerSwitchSpy.voltage() == 230)
        #expect(DimmerSwitchSpy.steps() == 10)
    }
}
```

From Swift 6.2, the type's conformance must not belong to one actor, as in `extension LiveFeatureFlags: @MainActor FeatureFlags`, unless the protocol is on a global actor itself. In a test target that is on the main actor by default, a type gets such a conformance to a protocol of another module by itself: write `nonisolated struct LiveFeatureFlags: FeatureFlags`. In Swift 6 mode, the argument must also be a type written by name, not a value of type `any FeatureFlags.Type`.

A protocol that declares an `init` has `forwardStatics(to:)` too, and its `init` still makes the double.

A class or an actor of your own that names the protocol gets `forwardStatics(to:)` for its `@Spied` static functions, and `init(forwardingTo:)` for the others. With only static ones, it gets no such initializer. The test below uses `.freshSpies(_:)`, which needs Swift 6.1; on Swift 6.0, use `withFreshSpies` as above:

```swift
@GenerateSpies(forwardingTo: (any FeatureFlags).self)
final class SpyFeatureFlags: FeatureFlags {
    @Spied static func isEnabled(_ flag: String) -> Bool
}
```

```swift
@Test("The old editor opens by default", .freshSpies(SpyFeatureFlags.self))
func keepsTheOldEditorByDefault() {
    SpyFeatureFlags.forwardStatics(to: LiveFeatureFlags.self)

    #expect(!EditorScreen(flags: SpyFeatureFlags.self).usesNewEditor)
    // the shipped flags turn this one on
    #expect(SpyFeatureFlags.isEnabled("autosave"))
}
```

The macro doesn't see the protocol, so write each static function as the protocol does, `async` and `throws` included, and mark with `@Spied` only those the protocol declares: put any other static function in a double of its own. A static `@SpiedProperty` stays with the double.

A function whose requirement names `Self`, static or not, can't go to a fake, whose `Self` is another type. In a double that names the protocol, write its body yourself, without `@Spied`.

### What the fake never gets

Some requirements can't be passed on. Their spies answer as usual, and `init(forwardingTo:)` takes the first answer of each one that needs it, as in `CounterSpy(forwardingTo: counter, total: 7)`. The same shapes of a static requirement stay with the spy after `forwardStatics(to:)`:

- A function with a variadic parameter, `_ numbers: Int...`, which Swift hands the spy as an array it can't spread again.
- A function with an `@autoclosure @Sendable` parameter.
- A property whose `get` is `async` or throws, or that has an attribute, such as `@available`, and a property or a subscript with a `mutating` or `nonmutating` accessor.
- A function that names the `ID` of `Identifiable`, the protocol's own or a parent's, unless the protocol itself says which type that is, as with `var id: String { get }`. The macro reads names, not types, so in a protocol with a parent it takes a type of your own called `ID` for that one.
- In a class or an actor of your own, a static property.
- In a class that names a protocol with associated types, such as `(any Repository<Item>).self`, a property. In an actor of your own, every property.
- In a protocol on a global actor, a requirement marked `nonisolated` or on another actor, and the `id` of `Identifiable`. An attribute the macro doesn't know counts as an actor there, since it reads names, not types.

An actor's spies also keep these when they aren't static, since Swift lets no other actor hand them over:

- A `rethrows` function with a throwing closure.
- A function with an `inout` parameter that isn't `async`.
- A function, a subscript or a property that takes or gives a metatype Swift can't tell is `Sendable`, such as `Kind.Type` in `func load<Kind: Decodable>(_ kind: Kind.Type)`. Declare the parameter `Kind: Decodable & Sendable` to pass it on. A plain `Note.Type` stays with the spy whatever `Note` is, since the macro can't see whether it names a protocol.
- The `id` of `Identifiable`, unless the protocol declares it `nonisolated var id`.
- A requirement on a global actor, such as `@MainActor`, or with an attribute the macro doesn't know, which may be one.

A requirement marked `nonisolated` goes straight to the fake, whichever of the first three it is.

Some protocols get no `init(forwardingTo:)`:

- A protocol that declares an `init`, and an actor protocol that declares its own `unownedExecutor`. Their static requirements still go to a type.
- A protocol with an associated type that isn't among its primary ones and that no `where` clause fixes: write `protocol Repository<Item>` for `RepositorySpy<Product>(forwardingTo: fake)`.
- A protocol with no requirement of its own that can be passed on.

When a property or a subscript with a `set` goes to the fake, or any `@SpiedProperty` of a class double does, the fake must be a class: a set would change only the spy's copy of a struct. The spy calls the fake wherever the code under test calls the spy, so a fake that isn't safe to call from two tasks at once isn't safe behind a spy either. The spy records a call, then makes it, so two calls made at the same time can reach the fake in the other order than the spy recorded them.

For any other double, write the spies by hand: <doc:WriteASpyByHand> shows a double in front of a fake.

## See Also

- <doc:GenerateADoubleNextToYourProtocol>
- <doc:GiveEachTestItsOwnStaticSpies>
- <doc:ScriptASpyAndReadItsCalls>
- <doc:WriteASpyByHand>

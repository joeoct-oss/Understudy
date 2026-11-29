<p align="center">
  <img src=".github/assets/social-preview.png" alt="Understudy: pure Swift test doubles that stand in for the real thing. A mask with a dashed second mask behind it.">
</p>

# Understudy

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/joeoct-oss/Understudy)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fjoeoct-oss%2FUnderstudy%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/joeoct-oss/Understudy)

**Mocks and fakes for your Swift tests, written for you.** Mark the functions and properties your fake stands in for, and Understudy's Swift macros record every call and answer the way your test says.

These stand-ins are called *test doubles*, as a stunt double stands in for an actor: a test uses one in place of a real dependency, such as a network client, a database or a clock, so the test decides what it answers and can check how it was called.

It has three tools, in two products:

- **Spies** (`Understudy`): `@GenerateSpies` writes a test double for your protocol. Each function and property gets a spy that records its calls and gives scripted answers.
- **Test clock** (`Understudy`): `TestClock` moves only when your test moves it, so code that waits can be tested without real time passing.
- **Sample values** (`UnderstudySamples`): `@Sample` writes `sample(...)` for a struct, so a test gets a complete value in one call.

**Contents:** [Install](#install) · [Quick start](#quick-start) · [Spies](#spies) · [Test clock](#test-clock) · [Sample values](#sample-values) · [What the macros refuse](#what-the-macros-refuse) · [What 1.x promises](#what-1x-promises)

The API docs for both products are on the [Swift Package Index](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation), built for each release. [Understudy's docs](https://swiftpackageindex.com/joeoct-oss/Understudy/documentation/understudy) there also hold a tutorial, *Write your first test double*, and guides for scripting answers by argument, testing code that waits, checking calls across doubles, static spies in parallel tests, strict mocks, and protocols that declare an `init`. Every example in them is compiled and run by the tests in `Tests/UnderstudyTests/Guides/`.

## Install

Understudy needs Swift 6.0 or later and runs on Apple platforms (iOS 13, macOS 10.15, tvOS 13, watchOS 6, visionOS 1) and Linux. Its one dependency is swift-syntax 602 or later, which SwiftPM picks for you.

Add the package, then add `Understudy` to your **test targets**. Your shipped code never depends on it.

```swift
dependencies: [
    .package(url: "https://github.com/joeoct-oss/Understudy", from: "1.0.1"),
],
targets: [
    .testTarget(
        name: "AppTests",
        dependencies: [
            "App",
            .product(name: "Understudy", package: "Understudy"),
        ]
    ),
]
```

To use `@Sample`, add `UnderstudySamples` to the target that declares your structs, even an app target. See [Sample values](#sample-values).

## Quick start

Your app has a protocol:

```swift
protocol Catalog {
    func product(id: Int) -> Product?
}
```

In your test target, write a class that conforms to it. Put `@GenerateSpies` on the class and `@Spied` on each function, with no body:

```swift
import Testing
import Understudy

@GenerateSpies
final class SpyCatalog: Catalog {
    @Spied func product(id: Int) -> Product?
}

@Test
func showsTheProductItWasOpenedWith() {
    let catalog = SpyCatalog()
    catalog.productSpy.willReturn(.apple)

    let screen = ProductScreen(id: 7, catalog: catalog)

    let expectedIDs = [7]
    #expect(screen.title == "Apple")
    #expect(catalog.productSpy.calls == expectedIDs)
}
```

The macro writes the function's body and a spy named after it: `productSpy`. Because the class conforms to your protocol, the compiler keeps the double in step with the real thing.

## Spies

- [Read the calls](#read-the-calls)
- [Script answers](#script-answers)
- [Typed throws](#typed-throws)
- [Properties](#properties)
- [Subscripts](#subscripts)
- [Static members](#static-members)
- [Async calls](#async-calls)
- [Call order](#call-order)
- [Strict mocks](#strict-mocks)
- [Reset](#reset)
- [Generic functions](#generic-functions)
- [Actors](#actors)
- [Doubles next to your protocol](#doubles-next-to-your-protocol)
- [Spies by hand](#spies-by-hand)

### Read the calls

Each spy keeps every call, in order:

```swift
catalog.productSpy.calls      // [7, 9]
catalog.productSpy.callCount  // 2
catalog.productSpy.lastCall   // 9
catalog.productSpy.wasCalled  // true
```

A function with several parameters records them as a labelled tuple: `search(for query: String, limit: Int)` gives `searchSpy.lastCall?.query` and `searchSpy.lastCall?.limit`. Overloads add their labels to the spy's name, such as `removeIdSpy` for `remove(id:)` and `removeNamedSpy` for `remove(named:)`.

### Script answers

Every function answers something from the start, so a double is never called with nothing to answer. `Void` answers `()` and an optional answers `nil`. A string answers `""`, a number `0`, a `Bool` `false`, and an array, dictionary or set answers empty, unless you pass another answer when you make the double. Any other type, such as your own `Product`, has to be passed:

```swift
@GenerateSpies
final class SpyPricing: Pricing {
    @Spied func price(of id: Int) -> Int
    @Spied func product(id: Int) -> Product
}

let pricing = SpyPricing(product: .apple)              // price answers 0
let pricier = SpyPricing(price: 10, product: .apple)   // price answers 10
```

The macro reads the type as you wrote it, so a typealias of `String` has to be passed too. `Swift.String` and the other standard types written with their module get their value like `String` does.

Change the answer at any point in the test:

```swift
pricing.priceSpy.willReturn(12)               // every later call
pricing.priceSpy.willReturnNext(1, then: 2)   // the next two calls, then back to 12
pricing.priceSpy.willAnswer { productID in productID * 100 }  // worked out from the input

loader.loadSpy.willThrow(LoadError.offline)   // a function that throws
loader.loadSpy.willGiveNext(.failure(LoadError.offline), then: .success("ok"))
```

Answer by argument, for the calls a test names:

```swift
catalog.productSpy.willReturn(.lamp, for: 1)                                 // calls with 1
catalog.productSpy.willReturn(.chair, when: { productID in productID > 100 })  // calls the condition accepts
loader.loadSpy.willThrow(LoadError.notFound, for: "missing.json")
loader.loadSpy.willThrow(LoadError.offline, when: { path in path.hasPrefix("https:") })
```

`for:` takes an `Equatable` input. A function with several parameters records a labelled tuple, which isn't `Equatable`, so it uses `when:`: `orders.placeSpy.willReturn(.paid, when: { order in order.productID == 7 && order.express })`.

A call gets the newest answer by argument that matches it. A call none matches gets the next answer from `willReturnNext` or `willGiveNext`, then the standing answer, as before: queued answers go, in order, to the calls no answer by argument names, and a call answered by argument leaves the queue as it is. `willReturn(_:)`, `willThrow(_:)` and `willAnswer(_:)` answer every later call, so they drop the answers by argument scripted before them: script the default first, then the exceptions. `reset()` keeps them, and a held call resumed with `resumeWithScriptedAnswer()` gets the one that matches it. A `when:` condition runs outside the spy's lock, before the call is recorded, so it may read the spy and sees the calls before this one. Expectations take their condition as `where:` instead (see [Strict mocks](#strict-mocks)).

### Typed throws

A function that throws one error type, such as `throws(AuthError)`, works like any function that throws. Script its error the same way:

```swift
@GenerateSpies
final class SpyAuth: AuthService {
    @Spied func signIn(email: String, password: String) async throws(AuthError) -> Account
}

auth.signInSpy.willThrow(AuthError.wrongPassword)   // the caller catches an AuthError
```

`willThrow` takes any error, so the type is checked when the test runs: an error of another type stops the test with a message that names the spy and both types.

### Properties

Mark a `var` with `@SpiedProperty` and give it a type. Give it a first value too, or pass one when the double is made. Without either, it starts as `nil`, `""`, `0`, `false` or empty, as a function's answer does, and any other type has to be passed:

```swift
@GenerateSpies
final class SpySession: Session {
    @SpiedProperty var user: String
    @SpiedProperty var token: String?
    @SpiedProperty var theme: String = "light"   // starts as "light"; the init doesn't ask
}

let session = SpySession(user: "ana")
session.token = "abc"

session.tokenSpy.sets       // ["abc"]
session.userSpy.getCount    // how many times `user` was read
session.userSpy.willReturn("bo")
```

A set changes what later gets answer, as a real property would.

`@SpiedProperty` works in a class, a `Sendable` class and an actor. For a double written by hand, with no macro, use the `@Recorded` property wrapper. `$user` is its spy:

```swift
@Recorded var user = "ana"

session.$user.sets
```

`@Recorded` can't go in an actor, where reading `$user` would need `await`, or in a `Sendable` class, which can't hold the wrapper's `var` storage.

### Subscripts

Swift needs a body for a subscript in a class, so mark its `get`, and its `set` if it has one, with `@Spied` and give each an empty body:

```swift
@GenerateSpies
final class SpyList: ItemList {
    subscript(index: Int) -> Item { @Spied get {} @Spied set {} }
}

let list = SpyList(subscript: .apple)
list.subscriptSpy.willReturn(.pear)
list[2] = .plum

list.subscriptSpy.calls                    // the index of every get
list.subscriptSetSpy.calls.map(\.index)    // [2]
```

Gets go to `subscriptSpy` and sets to `subscriptSetSpy`, which keeps the index and the `newValue`. A get-only subscript has only `subscriptSpy`. Several indices are kept as a labelled tuple, and overloads add the index names, such as `subscriptRowColumnSpy` for `subscript(row:column:)`.

`@Spied` on a `get` or `set` needs Swift 6.4 or later. With an older Swift, use [a double next to your protocol](#doubles-next-to-your-protocol), whose subscript requirements are written the same way on every Swift version.

### Static members

`@Spied static func` and `@SpiedProperty static var` work too. A static spy has no initializer to take its first answer, so it starts as `nil`, `()`, `""`, `0`, `false` or empty, and the test scripts any other with `willReturn`:

```swift
@GenerateSpies
final class SpyClock: Clock {
    @Spied static func now() -> Date?
}

@Suite(.freshSpies(SpyClock.self))
struct GreetingTests {
    @Test
    func showsTodaysDate() {
        SpyClock.nowSpy.willReturn(.distantPast)
    }
}
```

Put `.freshSpies(...)` on the suite or the test: each test then gets its own static spies, so tests that run in parallel never see each other's calls or answers. Without it, every test shares one set of static spies. A static requirement whose answer has no obvious first value, such as `Date`, is refused; make it optional.

**A protocol with an `init`, in the class form.** The class writes the `init` as a `convenience init` that makes the double with the answers it wants, and records the call through a static spy of its own:

```swift
@GenerateSpies
final class SpyRenderer: Renderer {
    convenience init(title: String) {
        self.init()
        Self.made(title: title)
    }

    @Spied static func made(title: String)
    @Spied func draw()
}

SpyRenderer.madeSpy.calls   // the title of every renderer the code made
```

Its limits:
- **Swift 6.1 or later** for `.freshSpies(...)`, which is a test scoping trait.
- **Tasks that leave the test** don't see its spies: a detached task or Dispatch work reads the shared ones, because task locals don't cross them. Child tasks and `async let` do see them.
- **A spy class next to a protocol** can't be named in a trait, because Swift doesn't look into macro expansions from a macro's arguments. Run the test's body in `try await ClockSpy.withFreshSpies { ... }` instead.

### Async calls

**Hold a call** to check what the screen shows while it waits, then resume it with the answer you choose:

```swift
let refresh = catalog.refreshSpy.holdNextCall()
let task = Task { await screen.reload() }

await refresh.arrived()
#expect(screen.isLoading)

refresh.resume(returning: ())
await task.value
#expect(!screen.isLoading)
```

`resume(throwing:)` fails the call instead, and `resumeWithScriptedAnswer()` gives the scripted answer. Calls you don't hold answer at once.

**Wait for a call** made from another task, instead of sleeping:

```swift
screen.startPolling()

let productID = try #require(await catalog.productSpy.nextCall())
#expect(productID == 7)
```

`nextCall()` gives each call once, in order, or `nil` when none comes in time (`within:`, one second by default).

### Call order

To check the order of calls across spies, watch them with one `CallOrder`:

```swift
let order = CallOrder {
    Watched(store.saveSpy, as: "save")
    Watched(sync.sendSpy, as: "send")
}

checkout.complete()

let expectedOrder = ["save", "send"]
#expect(order.names == expectedOrder)
```

`order.watch(spy, as: name)` adds a spy later. The order sees only calls made after it starts watching.

### Strict mocks

Tell a spy what to expect, and `verify()` reports every expected call that didn't happen and every call nobody expected, as Swift Testing issues at your test's line:

```swift
analytics.trackSpy.expect("checkout")
analytics.trackSpy.expect(times: 2) { event in event.hasPrefix("view") }

checkout.complete()

analytics.trackSpy.verify()
```

**Expect a range of calls.** `times:` also takes a range, for a count that may vary:

```swift
analytics.trackSpy.expect("opened", times: 1...)    // at least once
analytics.trackSpy.expect(times: 1...5) { event in event.hasPrefix("view") }
analytics.trackSpy.expect("closed", times: ...1)    // at most once
```

Every range type works: `1...`, `1...5`, `1..<5`, `...3` and `..<3`. A count outside the range is reported with the range in words, such as "expected at least 1 call with opened, got 0 calls" or "expected between 1 and 5 calls with a matching input, got 6 calls"; `1..<5` reads "between 1 and 4" and `..<3` "at most 2". A call a range accepts is expected, so a strict spy doesn't report it, and `times: 0...` allows the calls without asking for any. A range with no count in it, such as `5..<5`, can never be met, so it is reported as "expected a range of calls with no count in it". An integer, or no `times:` at all, still asks for an exact count.

`expectNoCalls()` makes any call a failure. A spy with no expectations stays lenient. Check state first, and keep a mock for an effect the user relies on, such as an event sent or a message posted.

**Verify by itself.** With `.verifiesMocks` on a test or a suite, every spy given an expectation is checked when the test ends, so a forgotten `verify()` can't pass silently:

```swift
@Test(.verifiesMocks)
func checkoutSendsOneEvent() {
    analytics.trackSpy.expect("checkout")
    checkout.complete()
}   // an unmet expectation is reported at the expect line
```

- An expectation not met is reported at its `expect` line, and a call nobody expected at the test.
- A spy with no expectations is never checked, so lenient stays the default.
- It covers `Spy` and `ThrowingSpy`, static spies, a spy whose input isn't `Sendable`, expectations set in a suite's `init`, and each case of a parameterized test on its own. It works next to `.freshSpies`.
- `verify()` still works, for a check in the middle of a test, and a problem it reported isn't reported again.

Its limits:

- **It needs Swift 6.1 or later**, where test traits can wrap a test. On Swift 6.0 it doesn't exist, and `verify()` works as before.
- **It doesn't see an `expect` called from a detached task or from Dispatch work**, because task locals don't reach those. Set expectations in the test, or call `verify()` for those spies.
- **It checks after the test returns**, off the test's actor, so an input that other work still changes then is matched as it is then.
- **It is opt-in.** A strict spy without the trait still needs `verify()`.

`verify()` and the expectations need Swift Testing; everything else works with any test framework.

### Reset

`reset()` forgets what happened so far (the calls, a property's gets and sets, where `nextCall()` was, and the expectations) and keeps the scripted answers. Use it to check one step of a test at a time:

```swift
checkout.addItem(.apple)
analytics.trackSpy.reset()

checkout.complete()

let expectedEvents = ["checkout"]
#expect(analytics.trackSpy.calls == expectedEvents)
```

A `CallOrder` keeps the names it has; make a new one for the next step.

### Generic functions

A generic function can be `@Spied` when each generic parameter is a whole type (`T`), or sits inside an array, an optional, a dictionary's value or a set (`[T]`, `T?`, `[String: T]`, `Set<T>`). The spy records `T` as `any` of its constraints, or `Any`, in the same container, and casts the answer back to the type the caller asks for:

```swift
@GenerateSpies
final class SpyCache: Cache {
    @Spied func value<Value: Decodable>(for key: String) -> Value?
}

cache.valueSpy.willReturn(42)
let count: Int? = cache.value(for: "count")   // 42
```

```swift
@Spied func tags<T: Tag>(_ items: [T]) -> [T]   // tagsSpy records [any Tag]

let tags: [Label] = session.tags([.new])
```

A set is recorded as `Set<AnyHashable>`, because `any Tag` can't go in a set.

An answer of the wrong type stops the test with a message naming the spy and both types.

### Actors

`@GenerateSpies` works on an actor as on a class. The spies are `nonisolated`, so a test reads them without `await`:

```swift
@GenerateSpies
actor SpyStore: Store {
    @Spied func save(_ item: Item) async throws
}

try await store.save(.apple)
#expect(store.saveSpy.callCount == 1)
```

A class or protocol under a global actor, such as `@MainActor`, works too: a protocol's spy gets the same global actor, and the static spies of either are `nonisolated`, so a test reads them without `await`. The macros know a global actor by its name ending in `Actor`; one with another name isn't seen as one. They see only a global actor written on the double or protocol itself, outside `#if`: not one it gets from a protocol it conforms to or a superclass, so write `@MainActor` on such a class.

### Doubles next to your protocol

On a protocol in your own code, `@GenerateSpies` writes the double next to it, named with `Spy` added:

```swift
@GenerateSpies
protocol Clock {
    var now: Double { get }
    func sleep(for seconds: Double) async
}

let clock = ClockSpy(now: 0)
```

That protocol's target then depends on Understudy, so prefer the class form for protocols in shipped code. A protocol that inherits `Actor` gets an actor spy.

**Associated types.** The spy is generic, with one generic parameter per associated type, in order, keeping its constraints. The test names the type:

```swift
@GenerateSpies
protocol Repository {
    associatedtype Item: Equatable
    func item(id: Int) -> Item?
}

let repository = RepositorySpy<Product>()
repository.itemSpy.willReturn(.lamp)
```

An associated type's default (`= String`) is ignored, because Swift has no default generic arguments. In a `Sendable` protocol and in an actor protocol, each generic parameter is also `Sendable`, because the spy stores values of it. A `where` clause on an associated type or on the protocol, and a static requirement next to an associated type, need the class form: a generic class can't keep a static spy.

**Initializers.** For each `init` the protocol declares, the spy gets that `init` and a static spy that records what it was given, named like a function's: `initSpy`, or `initUserSpy` for `init(user:)` when there are several. The `init` builds the double with its first answers, so each other requirement needs an obvious one (make the rest optional). One that throws has a `ThrowingSpy`, so the test can make it throw:

```swift
@GenerateSpies
protocol Session {
    init(user: String) throws

    func ping() -> Int
}

try await SessionSpy.withFreshSpies {
    _ = try start(SessionSpy.self)   // the code under test calls `S(user: "ana")`
    let expectedUsers = ["ana"]
    #expect(SessionSpy.initSpy.calls == expectedUsers)

    SessionSpy.initSpy.willThrow(SessionError.locked)
    #expect(throws: SessionError.locked) { try start(SessionSpy.self) }
}
```

The spy's own initializer, `SessionSpy(ping: 3)`, is unchanged and records nothing; an `init` keeps its `nonisolated` modifier as written. Under a global actor, a `nonisolated` `init` needs a spy whose own initializer takes no answer, since it can't set an answer that isn't `Sendable` from outside the actor; that initializer is then `nonisolated` too. When the protocol declares `init()` and the spy's own initializer would take nothing, the protocol's `init()` is the spy's, so the test's own `SessionSpy()` is recorded too. `initSpy` is a static spy, so run the test's body in `withFreshSpies` (see [Static members](#static-members)). A failable or generic `init`, and an `init` next to an associated type or in a protocol that inherits one with a spy, need the class form.

**Inherited protocols.** When the parent protocol has `@GenerateSpies` too, the child's spy stores the parent's spy and answers the parent's requirements through it. The child's initializer takes each parent's spy, first, so the parent's answers are set where its spy is made, and the test reads the parent's spies on the child's:

```swift
@GenerateSpies
protocol Base {
    func ping() -> Int
}

@GenerateSpies
protocol Child: Base {
    func pong(_ value: String)
}

let child = ChildSpy(base: BaseSpy(ping: 3))
child.ping()              // 3
child.pingSpy.callCount   // 1, read through the child
```

Several parents work the same way, `ProfileSpy(base: BaseSpy(), named: NamedSpy())`, and so does a parent that inherits another. For this, `@GenerateSpies` also writes `BaseSpyForwarding` next to every protocol, with the protocol's access level and global actor, and an extension of `Base` for the spies that adopt it. A parent's static requirements reach the parent's static spies, so a test runs its body in `try await BaseSpy.withFreshSpies { ... }` to get fresh ones (see [Static members](#static-members)).

Its limits:

- **The parent needs `@GenerateSpies`**, in its own module. One such as `Identifiable`, which the macro refuses, needs the class form. A parent without `@GenerateSpies` shows as the compiler's "cannot find 'BaseSpyForwarding' in scope".
- **A parent with associated types, an actor protocol, one that declares an `init`, or one declared inside another type** can't be forwarded to: the child's spy fails to build with a message saying why. Use the class form for the child.
- **An actor protocol that inherits another** needs the class form, because forwarding across the actor needs its own design.
- **A `Sendable` child needs `Sendable` parents**, because its spy stores theirs.
- **Names can clash.** A parent called `Base` gives the child a stored `baseSpy`, which clashes with the spy of a requirement named `base`, and two parents with a requirement of the same name clash too. The compiler reports both.

### Spies by hand

The macros write calls to `Spy`, `ThrowingSpy` and `PropertySpy`. Use them yourself for anything the macros don't cover:

```swift
final class SpyCatalog: Catalog {
    let productSpy = Spy<Int, Product?>(returning: nil)

    func product(id: Int) -> Product? {
        productSpy(id)
    }
}
```

`ThrowingSpy` does the same for functions that throw. In an async function, call `await productSpy.respond(to: id)`, so the test can hold the call. All three work under Swift 6 strict concurrency, in main-actor and `Sendable` doubles alike.

## Test clock

`TestClock` is a clock that moves only when your test moves it. Code that waits, such as a retry delay, a debounce or a timeout, takes a clock with the real one as its default:

```swift
final class AuthService {
    private let clock: any Clock<Duration>

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    func signIn(email: String, password: String) async throws -> Account {
        try await clock.sleep(for: .milliseconds(400))
        // ...
    }
}
```

The test passes a `TestClock` and moves it, so no real time passes:

```swift
@Test
func signInWaitsForTheServer() async throws {
    let clock = TestClock()
    let auth = AuthService(clock: clock)

    async let account = auth.signIn(email: "ana@example.com", password: "pw")
    await clock.advance(by: .milliseconds(400))

    #expect(try await account.email == "ana@example.com")
}
```

- `now` starts at zero, and the clock never goes back: `advance(to:)` with an instant in the past moves nothing.
- `advance(by:)` and `advance(to:)` wake each sleep the window reaches, in deadline order, with `now` set to each sleep's deadline as it wakes. A sleep that starts during the advance, inside the window, wakes in the same call. `advance()` lets ready work run without moving time, and `run()` moves on until nothing waits.
- A sleep until a deadline already reached returns at once, and a cancelled sleep throws `CancellationError`, as the system clocks do.

**What `advance` promises:**

- A woken task reads `now` as the deadline it woke at, until it sleeps again or the next advance ends, so its next sleep counts from when it woke.
- After each wake, `advance` lets other tasks run until the woken code sleeps on the clock again, even when it hops across actors and the main actor, and wakes that sleep in the same call. It waits up to 10 ms of real time for this. Before the first wake it lets work run for 10 ms too, and for up to 100 ms while nothing sleeps on the clock, so a task just started reaches its first sleep.
- Woken code that takes longer, such as code waiting on real network or disk work, may still be running when `advance` returns, because Swift has no public way to know when every task has reached its next suspension. It never misses its deadlines, though: a sleep it starts later, inside the window the clock has passed, returns at once.
- A sleep from a task the clock never woke, started after `advance` returns, counts from the clock's time then.

**Give a test that uses the clock a time limit,** `@Test(.timeLimit(.minutes(1)))`, so a sleep that is never woken fails the test instead of stalling the run. The limit cancels only the test's own work, so start the sleeping work as child work of the test, such as the `async let` above: cancelling a test doesn't cancel an unstructured `Task`, and a test that waits on one still stalls.

Its limits:

- **It needs macOS 13, iOS 16, tvOS 16 or watchOS 9**, where Swift's `Clock` arrived. The rest of the package keeps its older floor.
- **It only helps code that takes a clock.** Code that calls `Task.sleep(for:)` directly still waits for real; change it to `clock.sleep(for:)` with the clock as a parameter.
- **Another package's `TestClock`.** A widely used clocks package has a type with the same name. A test target that imports both writes `Understudy.TestClock`.

## Sample values

`@Sample` on a struct writes `static func sample(...)`, with a default for every property, so a test names only the values it is about:

```swift
import UnderstudySamples

@Sample
public struct Product: Equatable {
    let productID: UUID
    let name: String
    let price: Decimal
    var stock: Int = 5
    @SampleDefault("EGP") let currency: String
    let seller: Seller    // Seller has @Sample too
}

// In a test
let free = Product.sample(price: 0)
```

Add `UnderstudySamples` to the target that declares the struct. It knows nothing about spies, and `sample(...)` is compiled in debug builds only, so a release build carries none of it:

```swift
.target(
    name: "App",
    dependencies: [
        .product(name: "UnderstudySamples", package: "Understudy"),
    ]
),
```

The defaults:

| Type | Default |
|---|---|
| `String`, `Substring` | `""` |
| Numbers, `Decimal` | `0` |
| `Bool` | `false` |
| Optionals | `nil` |
| Arrays, dictionaries, sets | empty |
| `Date` | `Date(timeIntervalSince1970: 0)` |
| `UUID` | all zeros |
| `URL` | `https://example.com` |
| Any other type | its own `.sample()` |

A property's own initial value is its default, and `@SampleDefault(value)` sets another. A `let` with a value, a computed property and a static one aren't parameters. `sample(...)` is as visible as the struct.

Its limits:

- **Structs only**, with their memberwise initializer (or one that takes every stored property).
- **Every stored property needs a written type**, such as `var stock: Int = 5`.
- **A type with no default and no `@Sample`**, such as a closure, stops the build with "has no member 'sample'". Give it one: `@SampleDefault(Money(amount: 0))`.
- **A nested type must be as visible as the struct**, so a public struct can't default to an internal type's `.sample()`.

## What the macros refuse

Each of these is a compile error at the line it's about, saying what to do instead. Where there is one clear fix, such as `let` to `var`, removing a `@Spied` function's body, naming a parameter, adding a property's type, or `@Recorded` to `@SpiedProperty` in an actor or a `Sendable` class, your editor offers it as a fix-it. You can write any of them with [spies by hand](#spies-by-hand).

| Requirement | Why |
|---|---|
| A `static` member whose answer has no obvious first value | No initializer takes its first answer; make it optional. |
| A generic parameter inside a closure, a tuple or another generic type (`Result<T, E>`), a `where` clause, a parameter pack | A spy records one input type, and only these containers can be recorded and cast back. |
| `rethrows`, or a function that throws its own generic type (`throws(E)` with `<E: Error>`) | The spy can't tell when the function may throw, or which type it throws. |
| `inout` or `@autoclosure` parameters, opaque (`some`) return types | A spy can't keep or hand back these safely. |
| `mutating` functions | The macro writes classes and actors. |
| A parameter named `_` with no internal name | The body has no name to pass to the spy; name it. |
| Two requirements that would share a spy name | Rename one, or give the overloads different labels. |
| A failable or generic protocol `init`, or one next to a requirement with no obvious first answer, a `nonisolated` one under a global actor next to a requirement that needs a first answer, or one whose labels and types the spy's own initializer also takes, in order (its defaults would let a call to it reach the `init`); a generic, `static`, `async` or throwing subscript | The macro can't write them; use the class form or write it by hand. |
| A protocol that inherits a standard library protocol, such as `Identifiable`, or a protocol written with its associated types (`Box<Int>`); an actor protocol that inherits another | There is no spy to forward to, or forwarding across the actor needs its own design; use the class form. See [Doubles next to your protocol](#doubles-next-to-your-protocol). |
| A `where` clause on an associated type or on a protocol with associated types, or a static requirement or an `init` next to an associated type | A generic parameter can't keep the clause, and a generic class can't keep a static spy; use the class form. |
| An `init` in a protocol that inherits one with `@GenerateSpies` | The spy's own initializer takes the parent's spy, which the `init` can't pass; use the class form. A protocol with an `init` can't be a parent either. |

## What 1.x promises

From 1.0.0 on, versions follow [Semantic Versioning](https://semver.org/):

- **Your tests keep compiling.** Every 1.x version keeps the public API of 1.0.0: nothing public is removed or renamed, no signature, argument label or default changes, and no protocol gains a requirement you'd have to write. [CI](.github/workflows/ci.yml) compares the `Understudy` library's public API with the latest release on every change to the package's code (which changes count is in [`scripts/ci-legs.py`](scripts/ci-legs.py)) and on every push to main, and fails one that breaks this.
- **The code the macros write can improve in a minor version,** as long as code that uses the double still compiles: an initializer argument can gain a default, and a requirement the macros refused can become one they write. Their error messages and fix-its can be reworded.
- **The same toolchains keep working:** Swift 6.0 or later, in Swift 5 or Swift 6 language mode, and swift-syntax 602 or later. The swift-syntax range only grows.
- **The same platforms keep working:** the ones under [Install](#install).
- **Bug fixes come in patch versions.** A change in behaviour your tests could notice, other than a fix, waits for a minor version and is listed in the [CHANGELOG](CHANGELOG.md).

A change that would break any of this waits for 2.0.0.

## License

MIT. See [LICENSE](LICENSE).

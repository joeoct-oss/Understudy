//
//  Macros.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Writes a test double: one ``Spy`` or ``ThrowingSpy`` per requirement, and the code that calls
/// it.
///
/// On a class, mark each function ``Spied()`` and give it no body, and each property
/// ``SpiedProperty()`` with a type and nothing else; the macro writes the code and the spy. The
/// shipped code stays untouched, and the compiler checks every signature against the protocol:
///
/// ```swift
/// @GenerateSpies
/// final class SpyCatalog: Catalog {
///     @Spied func product(id: Int) -> Product?
/// }
///
/// catalog.productSpy.willReturn(.apple)
/// #expect(catalog.productSpy.calls == expectedIDs)
/// ```
///
/// On an actor, it writes the same members, with spies a test reads without `await`. On a
/// protocol you own, it writes a class named after the protocol with `Spy` added, such as
/// `CatalogSpy`, next to it, or an actor when the protocol inherits `Actor`. The protocol's target
/// then depends on Understudy. A protocol with associated types gets a generic spy, one generic
/// parameter per associated type with its constraints and `where` clauses:
/// `RepositorySpy<Product>`. An associated type a `where` clause fixes to one type gets a
/// `typealias` instead. A protocol that
/// inherits another protocol with `@GenerateSpies` gets a spy that stores the parent's spy, taken
/// by its initializer, `ChildSpy(base: BaseSpy())`, and answers the parent's requirements
/// through it, with the parent's spies read on the child's: `child.pingSpy`. For that, the macro
/// also writes `<Name>SpyForwarding` next to every protocol.
///
/// A protocol's spy can stand in front of a working fake: `CatalogSpy(forwardingTo: fake)` records
/// every call and passes each one the test scripts no answer for on to `fake`. A requirement it
/// can't pass on, such as one with a variadic parameter, answers as usual, and that initializer
/// takes its first answer when it needs one. The spy of an actor protocol runs on its fake's
/// executor when it passes on a requirement that isn't `async` or `nonisolated`. A protocol with an
/// `init`, one with an associated type that is neither primary nor fixed, and an actor protocol
/// that declares its own `unownedExecutor` get no such initializer. Static requirements go to a
/// type instead, which the test gives with `ClockSpy.forwardStatics(to: SystemClock.self)`.
///
/// Each spy is named after its requirement with `Spy` added, such as `productSpy`; overloads add
/// their argument labels, such as `removeIdSpy` and `removeNamedSpy`. A requirement with several
/// parameters records a labelled tuple of them. A requirement that throws gets a ``ThrowingSpy``;
/// with a typed `throws`, the body rethrows the scripted error as that type, or as the type the
/// caller chose when it throws a generic parameter, and an error of another type stops the test,
/// naming the spy. A `rethrows` requirement gets a ``Spy`` that records every argument but its
/// throwing closures, and never calls them, so it never throws.
/// The double's initializer takes the first answer of every requirement and property, so a double
/// can't be called with nothing scripted. `Void` and optionals answer `()` and `nil`; a `String`,
/// a number, a `Bool` and an array, dictionary or set default to `""`, `0`, `false` and empty;
/// any other type is a required argument. A function or a subscript that returns an
/// `AsyncStream`, or an `AsyncThrowingStream` that fails with `any Error`, needs none either: each
/// call gets a stream the test feeds, whose ``StreamFeed`` or ``ThrowingStreamFeed`` is in a
/// ``StreamFeeds`` named after the requirement, such as `pricesFeeds`. A property gets a
/// ``PropertySpy``. An async requirement goes through ``Spy/respond(to:isolation:)``, so the test
/// can hold the call. A generic parameter `T` is recorded as `any` of its constraints, a class
/// included, and so is one inside an array, an optional, a dictionary's value, a set, a `Result`'s
/// success, a tuple or a closure: `[T]` as `[any Tag]`, `Set<T>` as `Set<AnyHashable>`, and its
/// metatype `T.Type` as `Any.Type`. A generic answer is cast back to the type the caller asks for.
/// A subscript gets a spy for its gets and one for its sets; see ``Spied()``.
///
/// A static requirement's spy lives in a box, held in a task local, so each test can have its own
/// with ``Testing/Trait/freshSpies(_:)``: `@Test(.freshSpies(SpyClock.self))`. Without the trait,
/// every test shares one box. A static spy has no initializer to take its first answer, so it
/// starts from the obvious one, and a requirement with none is refused. A function that returns a
/// stream the test can feed needs none: each call gets a stream of its own. The class or actor then
/// conforms to ``StaticSpies``.
@attached(member, names: arbitrary)
@attached(peer, names: suffixed(Spy), suffixed(SpyForwarding))
@attached(extension, conformances: StaticSpies, names: arbitrary)
public macro GenerateSpies() = #externalMacro(module: "UnderstudyMacros", type: "GenerateSpiesMacro")

/// Writes the spies of a class or an actor as ``GenerateSpies()`` does, and an
/// `init(forwardingTo:)` that puts those that aren't static in front of a working fake: a call the
/// test scripts no answer for goes to the fake, and every call is recorded. A requirement it can't
/// pass on, such as one with a variadic parameter, answers as usual. Name the protocol the fake
/// conforms to:
///
/// ```swift
/// @GenerateSpies(forwardingTo: (any Store).self)
/// final class SpyStore: Store {
///     @Spied func save(_ note: Note) async throws
/// }
///
/// let store = SpyStore(forwardingTo: InMemoryStore())
/// store.saveSpy.willThrow(StoreError.diskFull)
/// ```
///
/// A protocol's spy has `init(forwardingTo:)` without being asked. Write each requirement as the
/// protocol does, which the macro can't see: `async` on an actor's function when the protocol's is,
/// and a subscript's `@Spied set` only when the protocol's has a `set`. An actor's
/// `@SpiedProperty` stays with the double.
///
/// `@Spied` static functions go to a type instead, which the test gives with
/// `SpyStore.forwardStatics(to: InMemoryStore.self)`, for its own static spies only when they are
/// fresh: see ``Testing/Trait/freshSpies(_:)``. Each must be one of the protocol's. A static
/// `@SpiedProperty` stays with the double.
@attached(member, names: arbitrary)
@attached(extension, conformances: StaticSpies, names: arbitrary)
public macro GenerateSpies<Working>(forwardingTo protocolType: Working.Type) =
    #externalMacro(module: "UnderstudyMacros", type: "GenerateSpiesMacro")

/// Marks a function of a ``GenerateSpies()`` class that the macro writes. Give it no body.
///
/// On a subscript, mark its `get`, and its `set` if it has one, each with an empty body, which
/// Swift needs where a function needs none:
///
/// ```swift
/// subscript(index: Int) -> Item { @Spied get {} @Spied set {} }
///
/// list.subscriptSpy.willReturn(.apple)
/// #expect(list.subscriptSetSpy.calls.map(\.index) == [2])
/// ```
///
/// Its gets go to `subscriptSpy`, a ``Spy`` of the index, or a ``ThrowingSpy`` when the `get`
/// throws; an `async` get awaits that spy, so a test can hold it. Its sets go to `subscriptSetSpy`,
/// a ``Spy`` of the index and the new value. `@Spied` on a `get` or `set` needs Swift 6.4; a
/// protocol's subscript requirements work on every version.
@attached(body)
public macro Spied() = #externalMacro(module: "UnderstudyMacros", type: "SpiedMacro")

/// Marks a property of a ``GenerateSpies()`` class that the macro writes. Declare it as a `var`
/// with a type, and a first value if you like; the macro writes its getter and setter. With a first
/// value, `@SpiedProperty var user: String = "ana"`, the spy starts with it; without one, the
/// double's initializer takes it, as it takes a function's first answer. It works in a `Sendable`
/// class and in an actor, where ``Recorded`` can't.
@attached(accessor)
public macro SpiedProperty() = #externalMacro(module: "UnderstudyMacros", type: "SpiedPropertyMacro")

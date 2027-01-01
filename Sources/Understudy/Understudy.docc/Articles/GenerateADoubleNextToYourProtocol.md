# Generate a double next to your protocol

Put the macro on the protocol itself, and get a spy for it with no class to write.

## Overview

On a protocol in your own code, ``GenerateSpies()`` writes the double next to it, named with `Spy` added:

```swift
@GenerateSpies
protocol Clock {
    var now: Double { get }

    func sleep(for seconds: Double) async
}
```

```swift
let clock = ClockSpy(now: 0)
```

That protocol's target then depends on Understudy, so for protocols in shipped code prefer the class form, a class in your test target that conforms to the protocol, or the spy plugin: see <doc:GenerateSpiesForProtocolsInOtherModules>. A protocol that inherits `Actor` gets an actor spy.

### Associated types

The spy is generic, with one generic parameter per associated type, in order, keeping its constraints, except one a `where` clause fixes to one type (see below). The test names the type:

```swift
@GenerateSpies
protocol Repository {
    associatedtype Item: Equatable

    func item(id itemID: Int) -> Item?
}
```

```swift
let repository = RepositorySpy<Product>()
repository.itemSpy.willReturn(.lamp)
```

- An associated type's default (`= String`) is ignored, because Swift has no default generic arguments.
- In a `Sendable` protocol and in an actor protocol, each generic parameter is also `Sendable`, because the spy stores values of it.
- A static requirement next to an associated type needs the class form: a generic class can't keep a static spy.

A `where` clause on an associated type or on the protocol becomes the spy's `where` clause, with `Self.Item` written `Item`. An associated type a clause fixes to one type, such as `ID` in `where ID == Int`, gets no generic parameter: the spy declares `typealias ID = Int` instead, since Swift refuses a generic parameter that is the same type as another type, and the fixed type's own constraints move to what it is fixed to.

```swift
@GenerateSpies
protocol Shop {
    associatedtype Page: Sequence
    where Page.Element == Product
    associatedtype Cursor
    where Cursor: Hashable & Sendable
    associatedtype ProductID where ProductID == Int

    func page(
        after cursor: Cursor?
    ) async throws -> Page
    func product(id productID: ProductID) -> Product?
}
```

```swift
let firstPage: [Product] = [.lamp]
let shop = ShopSpy<[Product], String>(page: firstPage)
let page = try await shop.page(after: nil)
```

A clause that names `Self` itself, such as `where Self: Equatable`, a constraint that ties a fixed type to a generic one, such as `associatedtype Values: Sequence<Item> where Values == [Int]`, and clauses that would fix a type the spy keeps generic, such as `Values == [Item], Values == [Int]`, need the class form: the spy can't promise a conformance it doesn't write, a `where` clause can't say `[Int]: Sequence<Item>`, and Swift refuses a generic parameter fixed to one type.

### Initializers

For each `init` the protocol declares, the spy gets that `init` and a static spy that records what it was given. See <doc:DoubleAProtocolThatDeclaresAnInitializer>.

### Inherited protocols

When the parent protocol has ``GenerateSpies()`` too, the child's spy stores the parent's spy and answers the parent's requirements through it. The child's initializer takes each parent's spy, first, so the parent's answers are set where its spy is made, and the test reads the parent's spies on the child's:

```swift
@GenerateSpies
protocol Base {
    func ping() -> Int
}

@GenerateSpies
protocol Child: Base {
    func pong(_ value: String)
}
```

```swift
let child = ChildSpy(base: BaseSpy(ping: 3))
#expect(child.ping() == 3)
// read through the child
#expect(child.pingSpy.callCount == 1)
```

Several parents work the same way, `ProfileSpy(base: BaseSpy(), named: NamedSpy())`, and so does a parent that inherits another. For this, ``GenerateSpies()`` also writes `BaseSpyForwarding` next to every protocol, with the protocol's access level and global actor, and an extension of `Base` for the spies that adopt it. A parent's static requirements reach the parent's static spies, so a test runs its body in `try await BaseSpy.withFreshSpies { ... }` to get fresh ones. See <doc:GiveEachTestItsOwnStaticSpies>.

Its limits:

- **The parent needs ``GenerateSpies()``**, in its own module, unless it is `Identifiable`, `Equatable` or `Hashable` (see below). Another standard library protocol, such as `Comparable` or `Codable`, which the macro refuses, needs the class form. A parent without ``GenerateSpies()`` shows as the compiler's "cannot find 'BaseSpyForwarding' in scope".
- **A parent with associated types, an actor protocol, one that declares an `init`, one declared inside another type, a global actor protocol that declares the `id` of `Identifiable` or has a function or a subscript off its actor that isn't `async`, or an `Identifiable` protocol that names its `ID` with no `where` clause that fixes the type, such as `where ID == UUID`** can't be forwarded to: the child's spy fails to build with a message saying why. Use the class form for the child.
- **An actor protocol that inherits another protocol with a spy** needs the class form (`Identifiable`, `Equatable` and `Hashable` are fine), because forwarding across the actor needs its own design.
- **A `Sendable` child needs `Sendable` parents**, because its spy stores theirs.
- **Names can clash.** A parent called `Base` gives the child a stored `baseSpy`, which clashes with the spy of a requirement named `base`, and two parents with a requirement of the same name clash too. The compiler reports both.

### Identifiable, Equatable and Hashable

A protocol can inherit `Identifiable`, `Equatable` or `Hashable`, which need no spy of their own. When neither the protocol nor a parent it forwards to declares an `id`, its spy has the one Swift gives every class and actor, its `ObjectIdentifier`, so two spies always have different ids. When it declares one, the spy answers and records it like any property:

```swift
@GenerateSpies
protocol Account: Identifiable, Hashable {
    var id: UUID { get }

    func balance() -> Decimal
}
```

```swift
let accountID = UUID()
let account = AccountSpy(id: accountID, balance: 120)
#expect(account.id == accountID)
#expect(account.idSpy.getCount == 1)
```

**A spy equals only itself.** `==` is true only for the same spy, and `hash(into:)` hashes that identity, so a set of spies keeps each one once, and two spies with the same answers are two different doubles, even with the same `id`:

```swift
let checking = AccountSpy(id: UUID(), balance: 120)
let savings = AccountSpy(id: UUID(), balance: 900)
let accounts: Set = [checking, savings, checking]
#expect(accounts.count == 2)
```

A protocol that restates `==` or `hash(into:)` among its requirements gets the same members, and the spy doesn't spy them; an overload with other types, such as `func hash(into prefix: String) -> Int`, stays a requirement the spy answers. A test that needs two doubles to be equal by their values uses the class form, which writes its own conformances.

`Identifiable` reads `id`, and the standard library calls `==` and `hash(into:)`, off any actor, so on an actor protocol, or one with a global actor such as `@MainActor`, these members are `nonisolated`, as is the spy of that `id`, and a test reads them without `await`; an associated type that `id` uses must then be `Sendable`, which the spy adds, and so must a member of one that `id` names, such as `Model.Key` in `var id: Model.Key { get }`, which the spy's `where` clause asks for. The macro reads only the protocol it is on, so the protocol that declares `id` names `Identifiable` itself. Such a global actor protocol can't be forwarded to: a protocol that inherits it needs the class form.

A protocol that constrains or redeclares its own `ID`, such as `where ID == UUID` or `associatedtype ID = UUID`, declares `var id: ID { get }` too, or inherits it from a parent it forwards to: otherwise its spy's `id` would be its `ObjectIdentifier`, which the constraint rules out, so the macro refuses it. A redeclared `ID` keeps the `Hashable` that `Identifiable` asks of it on the spy's generic parameter, so `associatedtype ID = UUID` next to `var id: ID { get }` needs no `Hashable` of its own, and neither does an associated type that `where ID == Item` names. An `id` of type `ID` with no `ID` of the protocol's own, such as `var id: ID { get }` alone, makes `ID` a `Hashable` generic parameter of the spy, after its associated types, so its spy is written `AccountSpy<UUID>`. A constraint on another type's `ID`, such as `where Item.ID == UUID`, is fine, and so is an associated type's default, such as `associatedtype Item = ID`, since a default constrains nothing.

A protocol that inherits an `Equatable` one names `Equatable` again, and one that inherits a `Hashable` one names `Hashable` again, such as `protocol SavingsAccount: Account, Hashable`, so its spy writes `==` and `hash(into:)` too; naming only `Equatable` under a `Hashable` parent writes `==` alone. Without it, the child's spy fails to build with "does not conform to protocol 'Equatable'" or "'Hashable'".

## See Also

- <doc:WhatTheMacrosRefuse>
- <doc:WriteASpyByHand>

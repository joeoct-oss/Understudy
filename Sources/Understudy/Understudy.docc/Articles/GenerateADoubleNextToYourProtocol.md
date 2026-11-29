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

That protocol's target then depends on Understudy, so prefer the class form, a class in your test target that conforms to the protocol, for protocols in shipped code. A protocol that inherits `Actor` gets an actor spy.

### Associated types

The spy is generic, with one generic parameter per associated type, in order, keeping its constraints. The test names the type:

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
- A `where` clause on an associated type or on the protocol, and a static requirement next to an associated type, need the class form: a generic class can't keep a static spy.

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
#expect(child.pingSpy.callCount == 1)   // read through the child
```

Several parents work the same way, `ProfileSpy(base: BaseSpy(), named: NamedSpy())`, and so does a parent that inherits another. For this, ``GenerateSpies()`` also writes `BaseSpyForwarding` next to every protocol, with the protocol's access level and global actor, and an extension of `Base` for the spies that adopt it. A parent's static requirements reach the parent's static spies, so a test runs its body in `try await BaseSpy.withFreshSpies { ... }` to get fresh ones. See <doc:GiveEachTestItsOwnStaticSpies>.

Its limits:

- **The parent needs ``GenerateSpies()``**, in its own module. One such as `Identifiable`, which the macro refuses, needs the class form. A parent without ``GenerateSpies()`` shows as the compiler's "cannot find 'BaseSpyForwarding' in scope".
- **A parent with associated types, an actor protocol, one that declares an `init`, or one declared inside another type** can't be forwarded to: the child's spy fails to build with a message saying why. Use the class form for the child.
- **An actor protocol that inherits another** needs the class form, because forwarding across the actor needs its own design.
- **A `Sendable` child needs `Sendable` parents**, because its spy stores theirs.
- **Names can clash.** A parent called `Base` gives the child a stored `baseSpy`, which clashes with the spy of a requirement named `base`, and two parents with a requirement of the same name clash too. The compiler reports both.

## See Also

- <doc:WhatTheMacrosRefuse>
- <doc:WriteASpyByHand>

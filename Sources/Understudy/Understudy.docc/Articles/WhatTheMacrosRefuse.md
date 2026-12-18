# What the macros refuse

The requirements ``GenerateSpies()`` can't write a spy for, and what to do instead.

## Overview

Each of these is a compile error at the line it's about, saying what to do instead. Where there is one clear fix, such as `let` to `var`, removing a ``Spied()`` function's body, naming a parameter, adding a property's type, or ``Recorded`` to ``SpiedProperty()`` in an actor or a `Sendable` class, your editor offers it as a fix-it. You can write any of them with a spy by hand. See <doc:WriteASpyByHand>.

| Requirement | Why |
|---|---|
| A `static` member whose answer has no obvious first value | No initializer takes its first answer; make it optional. |
| A generic parameter inside a closure, a tuple or another generic type (`Result<Value, Failure>`), a constraint that names another generic parameter (`Item: Wrapped<Value>`) on a recorded value, a returned or a thrown generic (a set of it only when a class or an actor returns it), a `where` clause, a parameter pack | A spy records one input type, and only these containers can be recorded and cast back. |
| `rethrows`, a function that throws a type holding its own generic parameter (`throws(Wrapped<Failure>)`), one with a parameter named like the generic error type it throws (`_ Failure: Int` next to `throws(Failure)`), one that throws a generic parameter while it has a generic parameter named `Swift`, a typed throw next to a parameter named `Swift` (`_ Swift: Int`, which would hide the module its spy calls), or a typed throw of a type that starts a lookup with `understudyCaughtError`, the name its spy catches a wrong error as (a member or label of that name, `Errors.understudyCaughtError` or `(understudyCaughtError: Int)`, is fine) | The spy can't tell when the function may throw, or which type it throws. A function that throws the generic parameter itself, `throws(Failure)`, is fine; see <doc:DoubleGenericFunctionsAndActors>. |
| `inout` or `@autoclosure` parameters, opaque (`some`) return types | A spy can't keep or hand back these safely. |
| `mutating` functions | The macro writes classes and actors. |
| A parameter named `_` with no internal name | The body has no name to pass to the spy; name it. |
| Two requirements that would share a spy name | Rename one, or give the overloads different labels. |
| A failable or generic protocol `init`, or one next to a requirement with no obvious first answer, a `nonisolated` one under a global actor next to a requirement that needs a first answer, or one whose labels and types the spy's own initializer also takes, in order (its defaults would let a call to it reach the `init`); a generic or `static` subscript | The macro can't write them; use the class form or write it by hand. |
| A class's or actor's `@Spied` subscript with no index, `subscript() -> Int` | Its accessors go through a private subscript that needs an index of its own. Put the subscript in a protocol and spy that, or write it by hand. |
| A protocol that inherits a standard library protocol other than `Identifiable`, `Equatable` and `Hashable`, such as `Comparable` or `Codable`, or a protocol written with its associated types (`Box<Int>`); an actor protocol that inherits another protocol with a spy (`Identifiable`, `Equatable` and `Hashable` are fine) | There is no spy to forward to, or forwarding across the actor needs its own design; use the class form. See <doc:GenerateADoubleNextToYourProtocol>. |
| A clause or a constraint that names `Self` itself (`where Self: Equatable`) next to an associated type, a constraint that ties a fixed type to a generic one (`Values: Sequence<Item>` with `Values == [Int]`), clauses that would fix an associated type the spy keeps generic (`Values == [Item]` with `Values == [Int]`, or `Item == Base.Element` with `Base: Sequence<Int>`), or a static requirement or an `init` next to an associated type | The spy can't promise a conformance it doesn't write, a `where` clause can't constrain a fixed type, Swift refuses a generic parameter fixed to one type, and a generic class can't keep a static spy; use the class form. |
| An `init` in a protocol that inherits one with ``GenerateSpies()`` | The spy's own initializer takes the parent's spy, which the `init` can't pass; use the class form. A protocol with an `init` can't be a parent either. |

## See Also

- <doc:DoubleGenericFunctionsAndActors>
- <doc:DoubleAProtocolThatDeclaresAnInitializer>

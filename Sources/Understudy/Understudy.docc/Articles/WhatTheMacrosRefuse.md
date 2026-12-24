# What the macros refuse

The requirements ``GenerateSpies()`` can't write a spy for, and what to do instead.

## Overview

Each of these is a compile error at the line it's about, saying what to do instead. Where there is one clear fix, such as `let` to `var`, removing a ``Spied()`` function's body, naming a parameter, adding a property's type, or ``Recorded`` to ``SpiedProperty()`` in an actor or a `Sendable` class, your editor offers it as a fix-it. You can write any of them with a spy by hand. See <doc:WriteASpyByHand>.

| Requirement | Why |
|---|---|
| A `static` member whose answer has no obvious first value | No initializer takes its first answer; make it optional. |
| A generic parameter inside a closure, a tuple, a dictionary's key, a container in a set (`Set<[Value]>`) or a generic type other than `Set` and a `Result`'s success (`Page<Value>`), a `where` clause, a parameter pack | A spy records one input type, and only the containers in <doc:DoubleGenericFunctionsAndActors> can be recorded and turned back. |
| A `Result` whose error is a generic parameter, `Result<Value, Failure>` with `<Failure: Error>` | A `Result` can't hold an error recorded as `any Error` and give it back as `Failure`. Name the error type, `Result<Value, LoadError>` or `Result<Value, any Error>`. |
| A generic parameter whose constraint names another generic parameter (`Item: Wrapped<Value>`), when the function takes it, as itself or in an array, an optional, a dictionary's values or a `Result` (`items: [Item]`), returns it or throws it | The spy records it as `any` of its constraint, where the other generic parameter doesn't exist. A set of it is fine as a parameter, `items: Set<Item>`, which the spy records as `Set<AnyHashable>`, and as a protocol's answer; a class or an actor can't return one or take one `inout`. |
| A function that throws a type holding its own generic parameter, `throws(Wrapped<Failure>)` | The spy can't tell which type it throws. A function that throws the generic parameter itself, `throws(Failure)`, and a `rethrows` function are fine; see <doc:DoubleGenericFunctionsAndActors>. |
| A `rethrows` function whose throwing closure's type is a name, `_ body: Body` with `typealias Body = () throws -> Void` | The macros read a closure's type as written, so the spy would try to keep that closure, which doesn't escape. Write the closure type out, `_ body: () throws -> Void`. Write out every throwing closure's type: next to one that is written out, the macros can't tell a named one from any other type, so Swift reports it in the spy when it doesn't escape, and an optional one, `Body?`, is recorded and kept, though never called. |
| A `rethrows` function that takes a closure that neither throws nor escapes, `after finished: () -> Void` or `after finished: () throws(Never) -> Void` | Its spy records every argument that isn't a throwing closure, so it would try to keep that closure. Mark it `@escaping`, make it optional, or write the double by hand. |
| A parameter named like the generic error type the function throws, `_ Failure: Int` next to `throws(Failure)` | The parameter would hide the type the spy throws. |
| A generic parameter named `Swift` in a function that throws or returns a generic parameter, or takes one `inout` | It would hide the module the spy calls. |
| A parameter named `Swift`, `_ Swift: Int`, in a function with a typed throw other than `throws(any Error)` or `throws(Never)`, or in one that returns a generic parameter or takes one `inout`, a `rethrows` closure too | It would hide the module the spy calls. |
| A typed throw of a type that starts a lookup with `understudyCaughtError` | The spy catches a wrong error under that name. A member or a label of that name, `Errors.understudyCaughtError` or `(understudyCaughtError: Int)`, is fine. |
| `borrowing` and `consuming` parameters, opaque (`some`) return types | A spy can't keep or hand back these safely. |
| An `inout` parameter of a `some` type, `_ value: inout some Numeric` | Its type has no name for the spy to write the changed value back as. Give it a generic parameter, `<Value: Numeric>(_ value: inout Value)`. |
| An `@autoclosure` parameter that throws or is async in a function that isn't, `func log(_ text: @autoclosure () throws -> String)`, or that throws another error type than the function does | The spy evaluates the closure, so it has to be able to await it and pass its error on. |
| An `@autoclosure` parameter whose type is a name, `_ text: @autoclosure Message` with `typealias Message = () -> String`, or one that is a subscript's index | The macros read a type as written, so they can't see the type of the value; write the closure type out. A subscript would evaluate the closure on its get and on its set. An autoclosure whose value is a closure with a name for its type, `_ make: @autoclosure () -> Handler`, works on a protocol; on a `@Spied` function Swift reports it, since the macros can't tell that the value needs `@escaping`, so write that type out too, `_ make: @autoclosure () -> () -> Void`. |
| `mutating` functions | The macro writes classes and actors. |
| Operators, `static func <~ (_ lhs: Int, _ rhs: Int) -> Int` | A spy is named after its function, which an operator's name can't be. |
| A parameter named `_` with no internal name | The body has no name to pass to the spy; name it. |
| Two requirements that would share a spy name | Rename one, or give the overloads different labels. |
| A generic or `rethrows` protocol `init`, or one next to a requirement with no obvious first answer, a `nonisolated` one under a global actor next to a requirement that needs a first answer, or one whose labels and types the spy's own initializer also takes, in order (its defaults would let a call to it reach the `init`); a generic or `static` subscript | The macro can't write them; use the class form or write it by hand. |
| A class's or actor's `@Spied` subscript with no index, `subscript() -> Int` | Its accessors go through a private subscript that needs an index of its own. Put the subscript in a protocol and spy that, or write it by hand. |
| A protocol that inherits a standard library protocol other than `Identifiable`, `Equatable` and `Hashable`, such as `Comparable` or `Codable`, or a protocol written with its associated types (`Box<Int>`); an actor protocol that inherits another protocol with a spy (`Identifiable`, `Equatable` and `Hashable` are fine) | There is no spy to forward to, or forwarding across the actor needs its own design; use the class form. See <doc:GenerateADoubleNextToYourProtocol>. |
| A clause or a constraint that names `Self` itself (`where Self: Equatable`) next to an associated type, a constraint that ties a fixed type to a generic one (`Values: Sequence<Item>` with `Values == [Int]`), clauses that would fix an associated type the spy keeps generic (`Values == [Item]` with `Values == [Int]`, or `Item == Base.Element` with `Base: Sequence<Int>`), or a static requirement or an `init` next to an associated type | The spy can't promise a conformance it doesn't write, a `where` clause can't constrain a fixed type, Swift refuses a generic parameter fixed to one type, and a generic class can't keep a static spy; use the class form. |
| A protocol that inherits two parents of the same name from different modules, `protocol Shelf: Depot.Store, Store` | Each parent's forwarding protocol asks for its spy as `storeSpy`, each of a different type, so no spy can hold both; use the class form. |
| An `init` in a protocol that inherits one with ``GenerateSpies()`` | The spy's own initializer takes the parent's spy, which the `init` can't pass; use the class form. A protocol with an `init` can't be a parent either. |

## See Also

- <doc:DoubleGenericFunctionsAndActors>
- <doc:DoubleAProtocolThatDeclaresAnInitializer>

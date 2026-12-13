//
//  Sample.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Writes `static func sample(...)` on a struct, a class or an enum, so a test gets a complete
/// value in one call and names only the values it is about:
///
/// ```swift
/// @Sample
/// struct Product {
///     let id: UUID
///     let name: String
///     let price: Decimal
///     var stock: Int = 5
/// }
///
/// let free = Product.sample(price: 0)
/// ```
///
/// For a struct with no `init` of its own, `sample(...)` has one parameter per property the
/// memberwise initializer takes, each with a default, and builds the value with that initializer:
///
/// | Type | Default |
/// |---|---|
/// | `String`, `Substring` | `""` |
/// | Numbers, `Decimal` | `0` |
/// | `Bool` | `false` |
/// | Optionals | `nil` |
/// | Arrays, dictionaries, sets | empty |
/// | `Date` | `Date(timeIntervalSince1970: 0)` |
/// | `UUID` | all zeros |
/// | `URL` | `https://example.com` |
/// | Any other type | its own `.sample()` |
///
/// In a struct with no `init` of its own, a property's own initial value is its default, and
/// ``SampleDefault(_:)`` sets another one. Any other type is asked for its own `.sample()`, so a
/// property whose type has `@Sample` too just works. A `let` that has its value, a computed
/// property and a static one are left out. In a struct with its own `init`, a property's initial
/// value is not a default of `sample(...)`, whose defaults come from the `init`'s parameters, and
/// a `var` with an initial value and a ``SampleDefault(_:)`` mark needs an `init` parameter that
/// matches it, as below.
///
/// A struct that declares its own `init` has no memberwise initializer, so `sample(...)` calls that
/// `init` instead, with one parameter per parameter of the `init`, each with the default of its
/// type from the table above. A parameter's own default value is kept, and one written with no
/// label, such as `_ name: String`, takes the name the `init` reads it with as its label in
/// `sample(...)`:
///
/// ```swift
/// @Sample
/// struct Account {
///     let id: UUID
///     let email: String
///     let balance: Decimal
///
///     init(id: UUID, email: String, openingBalance: Decimal = 10) {
///         self.id = id
///         self.email = email
///         self.balance = openingBalance
///     }
/// }
///
/// let account = Account.sample(email: "ana@example.com")
/// // id all zeros, balance 10 (the init's own default)
/// ```
///
/// A struct that declares several marks the one `sample(...)` calls with ``SampleInit()``. A
/// ``SampleDefault(_:)`` mark on a stored property sets the default of one `init` parameter of
/// the property's type: the one the `init` reads by the property's name, or else the one labeled
/// with it. A mark that matches no parameter is an error at the mark,
/// even on a `var` with an initial value. A mark on a property no `init` can set, such as a
/// static one or a `let` with its value, is left alone, as without an `init`, and so is one on a
/// lazy property that no parameter matches. An `init` marked `@MainActor` makes `sample(...)`
/// and `samples(_:)` `@MainActor` too.
/// `sample(...)` and `samples(_:)` carry the `@available` attributes of the `init` they call.
///
/// A class gets `sample(...)` and `samples(_:)` the same way: they call the `init` it declares,
/// marked ``SampleInit()`` when there are several, or, when it declares none and every stored
/// property has a value of its own, its implicit `init()`, so `sample()` takes no parameters. They
/// return the class's own type, not `Self`, so a class that can be subclassed needs no
/// `required init`; a subclass's sample is therefore its parent's type. Members of a class
/// isolated to a global actor, such as a `@MainActor` view model, share its actor, so a test on
/// that actor calls them directly:
///
/// ```swift
/// @Sample
/// @MainActor
/// final class CartScreen {
///     let title: String
///
///     init(title: String) {
///         self.title = title
///     }
/// }
///
/// @Test @MainActor func showsItsTitle() {
///     let screen = CartScreen.sample(title: "Cart")
///     #expect(screen.title == "Cart")
/// }
/// ```
///
/// Beside it, `static func samples(_ count: Int) -> [Self]`, or a list of the class's own type
/// for a class, gives `count` complete values whose ids and names differ, the same on every
/// call, for a test of a list or of `Identifiable` code:
///
/// ```swift
/// let products = Product.samples(3)
/// // ids ...0001, ...0002, ...0003; names "Product 1", "Product 2", "Product 3";
/// // price 0 and stock 5 in each.
/// ```
///
/// The value at place 1, 2, 3 ... is `sample(...)` with only these values changed, for each
/// property that has no initial value and no ``SampleDefault(_:)``, or, for a struct or class
/// whose `sample(...)` calls an `init`, each `init` parameter with no default of its own and no
/// ``SampleDefault(_:)``:
///
/// | Type | Value at place `number` |
/// |---|---|
/// | `UUID` | the UUID whose last hex digits are `number`, such as `...0002` |
/// | `Int` and the other whole-number types | `number` |
/// | `String`, `Substring` | the type's name and `number`, such as `"Product 2"` |
///
/// Every other property, and one with an initial value or ``SampleDefault(_:)``, has the same value
/// in every element as in `sample(...)`, a nested `@Sample` type included. A whole number too
/// small for the place, such as an `Int8` past 127, wraps around. `samples(0)` is empty, and so is
/// a negative count. To change other values, map `sample(...)` over the places you want, such as
/// `(1...3).map { number in Product.sample(name: "Lamp \(number)") }`.
///
/// On an enum, `@Sample` writes `static func sample() -> Self`, which returns the first case, or
/// the case marked ``SampleCase()``, with the default of the table above for each associated value,
/// labelled or not. A value's own default
/// in the case comes first, and is used as written: one that builds the enum again, such as
/// `case wrapped(Node = .sample())`, never finishes. So a struct with an enum property gets its
/// sample with no ``SampleDefault(_:)``:
///
/// ```swift
/// @Sample
/// enum PaymentState {
///     case pending(since: Date)
///     case paid(receiptNumber: String, amount: Decimal)
/// }
///
/// @Sample
/// struct Order {
///     let id: UUID
///     let payment: PaymentState
/// }
///
/// let order = Order.sample()
/// // order.payment == .pending(since: Date(timeIntervalSince1970: 0))
/// ```
///
/// Mark another case with ``SampleCase()`` to make it the sample, which also keeps the sample when
/// the cases are reordered:
///
/// ```swift
/// @Sample
/// enum PaymentState {
///     case pending(since: Date)
///     @SampleCase case paid(receiptNumber: String, amount: Decimal)
/// }
///
/// // PaymentState.sample() == .paid(receiptNumber: "", amount: 0)
/// ```
///
/// A case with a value that is the enum itself, such as `Self`, `Node` or `Box<Node>`, is skipped
/// for the next case, so `sample()` doesn't build that enum inside itself. So is a case marked
/// `indirect`, or any case of an `indirect enum`, with a value that needs its type's own
/// `.sample()`, since that value may hold the enum. A value with a fixed default, an optional or
/// a collection can't, so its case is never skipped for it: they default to a fixed value, `nil`
/// or empty. A type nested in the enum, such as `Node.Payload`, isn't the enum. A case marked
/// `@available`, or declared inside `#if`, is skipped too, because it may not exist where
/// `sample()` is built.
///
/// Add `UnderstudySamples` to the target that declares the type, even an app target. It knows
/// nothing about spies, and `sample(...)` and `samples(_:)` are written inside `#if DEBUG`, so a
/// release build carries none of them:
///
/// ```swift
/// .target(
///     name: "App",
///     dependencies: [
///         .product(name: "UnderstudySamples", package: "Understudy"),
///     ]
/// ),
/// ```
///
/// `sample(...)` and `samples(_:)` are as visible as the struct or class, and an enum's `sample()`
/// as the enum: a test that imports a module without `@testable` can call a public type's sample.
///
/// Its limits:
///
/// - **Structs, classes and enums only**: a struct with its memberwise initializer, or with an
///   `init` of its own; a class with an `init` of its own, or with a value of its own for every
///   stored property. An actor is refused, and a class with neither is an error at the property
///   with no value. A property with a property wrapper counts as having a value, since the macro
///   can't see whether the wrapper has an `init()`; when it has none, the compiler says the class
///   has no initializers.
/// - **A subclass that declares no `init`** gets a `sample()` that calls `init()`, which it has
///   only when its superclass has one, as the macro can't see the superclass. Declare the `init`
///   to call in the subclass.
/// - **One `@Sample` class in a hierarchy**: a subclass inherits its parent's `sample(...)` and
///   `samples(_:)`, which return the parent's type. A subclass with `@Sample` of its own gets
///   functions of the same names, so `samples(_:)` is ambiguous where the type isn't written,
///   `sample()` may call the parent's, and the same parameters as the parent's don't build. The
///   macro can't see whether a superclass has `@Sample`, so put it on the parent or on the
///   subclasses, not on both.
/// - **The `init` must be one `sample(...)` can call**: written in the type's body, not in an
///   extension, which the macro can't see; outside `#if`; and not failable, `throws`, `async` or
///   generic, with no `inout`, variadic or `@autoclosure` parameter. Several `init`s with none
///   marked ``SampleInit()``, or a chosen `init` that breaks one of these, is an error that says
///   which `init` to mark or why the chosen one can't be called. An `init` in an extension leaves
///   the memberwise initializer in place, so `sample(...)` calls that one.
/// - **An enum's `sample()` takes no parameters**, and an enum gets no `samples(_:)`: a test that
///   wants another case or value writes it, such as `.paid(receiptNumber: "4242", amount: 5)`, and
///   `CaseIterable` already gives an enum's cases as a list. ``SampleDefault(_:)`` doesn't apply to
///   a case; give the value a default in the case instead, such as `case scheduled(days: Int = 3)`.
/// - **An enum's sample follows the order of its cases**, so moving another case first changes it,
///   unless a case is marked ``SampleCase()``.
/// - **An enum needs a case that isn't skipped**: one with no case, or whose every case is skipped
///   as above, is refused, and so is a ``SampleCase()`` mark on a case that would be skipped. In an
///   `indirect` enum, a case is skipped even when the type of its value can't hold the enum, as the
///   macro sees only names: give that value a default in the case, such as
///   `case shipped(by: Carrier = .sample())`, and the case is no longer skipped.
/// - **Every stored property needs a written type**, such as `var stock: Int = 5`.
/// - **A type with no default and no `@Sample`**, such as a closure, stops the build at that
///   parameter with "has no member 'sample'". Give it one with ``SampleDefault(_:)``, such as
///   `@SampleDefault(Money(amount: 0))`.
/// - **A struct or class that declares `sample` or `samples` itself**, or an enum with a case or
///   member named `sample`, gets a redeclaration error: rename its own member.
/// - **A nested type must be as visible as the type that holds it**, so a public struct, class or
///   enum can't default to an internal type's `.sample()`.
/// - **A default is copied as written**: a property's initial value, an `init` parameter's own
///   default and a ``SampleDefault(_:)`` value become defaults of the public `sample(...)` of a
///   public type, so one that names a less visible declaration, such as an internal
///   `static let`, doesn't build there. Make that declaration as visible as the type, or give the
///   parameter a ``SampleDefault(_:)`` whose value is.
/// - **Errors come in every build**: the sample code is written for debug builds only, but a
///   ``Sample()`` type it can't write a sample for, such as a struct with two unmarked `init`s, is
///   an error in release builds too, so the mistake shows where the attribute is.
/// - **An enum's sample can still build itself without end** when the macro can't see it: a
///   value's own default in the case that builds the enum, or a value whose type's own `sample()`
///   does, such as a class you wrote a `sample()` for that holds the enum's sample. Give that value
///   another default, or make another case the sample: move the ``SampleCase()`` mark to it, or,
///   when no case is marked, put it first.
/// - **Types are read by name**, so a type of your own named like a standard one, such as `Int8`,
///   `String` or `UUID`, gets that standard type's default and, in `samples(_:)`, its numbered
///   value, which may not build. Give the property a value or a ``SampleDefault(_:)``, and it
///   keeps that value instead.
@attached(member, names: named(sample), named(samples))
public macro Sample() = #externalMacro(module: "UnderstudySamplesMacros", type: "SampleMacro")

/// Sets the default of one property's `sample(...)` parameter, in a ``Sample()`` struct, or, in a
/// struct or class whose sample calls an `init`, of one parameter of that `init` of the
/// property's type: the one it reads by the property's name, or else the one labeled with it:
///
/// ```swift
/// @SampleDefault("EGP") let currency: String
/// @SampleDefault(Seller.sample(name: "Ana")) let seller: Seller
/// ```
///
/// Write the value's type in full, as in `Seller.sample(...)`, because the attribute can't see the
/// property's type. In a type whose sample calls an `init`, a mark that matches none of its
/// parameters is an error at the mark, and so is a mark inside `#if`, because `sample(...)` is
/// written once for every build; one on a static property or a `let` with its value is left
/// alone, and so is one on a lazy property that no parameter matches.
@attached(peer)
public macro SampleDefault<Value>(_ value: Value) =
    #externalMacro(
        module: "UnderstudySamplesMacros",
        type: "SampleDefaultMacro"
    )

/// Marks the case of a ``Sample()`` enum that its `sample()` returns, in place of the first case:
///
/// ```swift
/// @Sample
/// enum PaymentState {
///     case pending
///     @SampleCase case paid(receiptNumber: String, amount: Decimal)
/// }
/// ```
///
/// Mark one case, declared on its own line, that `sample()` could return: one outside `#if`, with
/// no `@available` mark, that doesn't hold the enum. A second mark, a mark on a line that declares
/// several cases, a mark on a case `sample()` would skip, a mark on anything but an enum case, and
/// a mark on a case of an enum without ``Sample()`` are each an error at the mark.
@attached(peer)
public macro SampleCase() = #externalMacro(module: "UnderstudySamplesMacros", type: "SampleCaseMacro")

/// Marks the `init` of a ``Sample()`` struct or class that its `sample(...)` calls, when the type
/// declares more than one:
///
/// ```swift
/// @Sample
/// struct Temperature {
///     let kelvin: Double
///
///     init(celsius: Double) {
///         kelvin = celsius + 273.15
///     }
///
///     @SampleInit
///     init(kelvin: Double) {
///         self.kelvin = kelvin
///     }
/// }
///
/// // Temperature.sample() == Temperature(kelvin: 0)
/// ```
///
/// Mark one `init`, written in the type's body outside `#if`, that `sample(...)` can call: not
/// failable, `throws`, `async` or generic. A second mark, a mark on an `init` inside `#if`, a mark
/// on anything but an `init`, a mark on an `init` in an extension or an enum, and a mark in a type
/// without ``Sample()`` are each an error at the mark.
@attached(peer)
public macro SampleInit() = #externalMacro(module: "UnderstudySamplesMacros", type: "SampleInitMacro")

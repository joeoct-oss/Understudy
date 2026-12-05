//
//  Sample.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Writes `static func sample(...)` on a struct, so a test gets a complete value in one call and
/// names only the values it is about:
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
/// `sample(...)` has one parameter per property the memberwise initializer takes, each with a
/// default, and builds the value with that initializer:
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
/// A property's own initial value is its default, and ``SampleDefault(_:)`` sets another one. Any
/// other type is asked for its own `.sample()`, so a property whose type has `@Sample` too just
/// works. A `let` that has its value, a computed property and a static one are left out.
///
/// Beside it, `static func samples(_ count: Int) -> [Self]` gives `count` complete values whose
/// ids and names differ, the same on every call, for a test of a list or of `Identifiable` code:
///
/// ```swift
/// let products = Product.samples(3)
/// // ids ...0001, ...0002, ...0003; names "Product 1", "Product 2", "Product 3";
/// // price 0 and stock 5 in each.
/// ```
///
/// The value at place 1, 2, 3 ... is `sample(...)` with only these values changed, for each
/// property that has no initial value and no ``SampleDefault(_:)``:
///
/// | Type | Value at place `number` |
/// |---|---|
/// | `UUID` | the UUID whose last hex digits are `number`, such as `...0002` |
/// | `Int` and the other whole-number types | `number` |
/// | `String`, `Substring` | the struct's name and `number`, such as `"Product 2"` |
///
/// Every other property, and one with an initial value or ``SampleDefault(_:)``, has the same value
/// in every element as in `sample(...)`, a nested `@Sample` type included. A whole number too
/// small for the place, such as an `Int8` past 127, wraps around. `samples(0)` is empty, and so is
/// a negative count. To change other values, map `sample(...)` over the places you want, such as
/// `(1...3).map { number in Product.sample(name: "Lamp \(number)") }`.
///
/// Add `UnderstudySamples` to the target that declares the struct, even an app target. It knows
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
/// `sample(...)` and `samples(_:)` are as visible as the struct: a test that imports a module
/// without `@testable` can call a public struct's sample.
///
/// Its limits:
///
/// - **Structs only**, with their memberwise initializer, or one that takes every stored property.
/// - **Every stored property needs a written type**, such as `var stock: Int = 5`.
/// - **A type with no default and no `@Sample`**, such as a closure, stops the build at that
///   parameter with "has no member 'sample'". Give it one with ``SampleDefault(_:)``, such as
///   `@SampleDefault(Money(amount: 0))`.
/// - **A struct that declares `sample` or `samples` itself** gets a redeclaration error: rename its
///   own member.
/// - **A nested type must be as visible as the struct**, so a public struct can't default to an
///   internal type's `.sample()`.
/// - **Types are read by name**, so a type of your own named like a standard one, such as `Int8`,
///   `String` or `UUID`, gets that standard type's default and, in `samples(_:)`, its numbered
///   value, which may not build. Give the property a value or a ``SampleDefault(_:)``, and it
///   keeps that value instead.
@attached(member, names: named(sample), named(samples))
public macro Sample() = #externalMacro(module: "UnderstudySamplesMacros", type: "SampleMacro")

/// Sets the default of one property's `sample(...)` parameter, in a ``Sample()`` struct:
///
/// ```swift
/// @SampleDefault("EGP") let currency: String
/// @SampleDefault(Seller.sample(name: "Ana")) let seller: Seller
/// ```
///
/// Write the value's type in full, as in `Seller.sample(...)`, because the attribute can't see the
/// property's type.
@attached(peer)
public macro SampleDefault<Value>(_ value: Value) =
    #externalMacro(
        module: "UnderstudySamplesMacros",
        type: "SampleDefaultMacro"
    )

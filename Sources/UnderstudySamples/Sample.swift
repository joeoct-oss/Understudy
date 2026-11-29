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
/// Add `UnderstudySamples` to the target that declares the struct, even an app target. It knows
/// nothing about spies, and `sample(...)` is written inside `#if DEBUG`, so a release build
/// carries none of it:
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
/// `sample(...)` is as visible as the struct: a test that imports a module without `@testable`
/// can call a public struct's sample.
///
/// Its limits:
///
/// - **Structs only**, with their memberwise initializer, or one that takes every stored property.
/// - **Every stored property needs a written type**, such as `var stock: Int = 5`.
/// - **A type with no default and no `@Sample`**, such as a closure, stops the build at that
///   parameter with "has no member 'sample'". Give it one with ``SampleDefault(_:)``, such as
///   `@SampleDefault(Money(amount: 0))`.
/// - **A nested type must be as visible as the struct**, so a public struct can't default to an
///   internal type's `.sample()`.
@attached(member, names: named(sample))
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

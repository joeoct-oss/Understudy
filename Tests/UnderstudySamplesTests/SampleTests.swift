//
//  SampleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySamples

/// What a test gets from `@Sample`: a complete value in one call, where it names only the values
/// it is about.
@Suite("Samples")
struct SampleTests {
    @Test("A sample fills every stored property with its default")
    func sampleFillsEveryStoredPropertyWithItsDefault() {
        let defaults = Defaults.sample()

        let noTags: [String] = []
        let noPrices: [String: Decimal] = [:]
        let noSizes: Set<Int> = []
        #expect(defaults.name == "")
        #expect(defaults.count == 0)
        #expect(defaults.ratio == 0)
        #expect(defaults.price == 0)
        #expect(defaults.isActive == false)
        #expect(defaults.note == nil)
        #expect(defaults.tags == noTags)
        #expect(defaults.prices == noPrices)
        #expect(defaults.sizes == noSizes)
        #expect(defaults.createdAt == Date(timeIntervalSince1970: 0))
        #expect(defaults.id == UUID(uuidString: "00000000-0000-0000-0000-000000000000"))
        #expect(defaults.link == URL(string: "https://example.com"))
    }

    @Test("A sample changes only the properties the test passes")
    func sampleOverridesOnlyTheGivenProperties() {
        let tags = ["home"]
        let free = Product.sample(price: 0, tags: tags)

        let expected = Product(
            id: Product.sample().id,
            name: "",
            price: 0,
            tags: tags,
            stock: 5,
            currency: "EGP",
            seller: Seller.sample()
        )
        #expect(free == expected)
    }

    @Test("A nested Sample type uses its own sample")
    func nestedSampleTypesUseTheirOwnSample() {
        let product = Product.sample()

        #expect(product.seller == Seller.sample())
    }

    @Test("A property's initial value is its default")
    func aPropertysInitialValueIsItsDefault() {
        let product = Product.sample()

        #expect(product.stock == 5)
    }

    @Test("SampleDefault sets the property's default")
    func sampleDefaultSetsThePropertysDefault() {
        let product = Product.sample()

        #expect(product.currency == "EGP")
        #expect(product.seller.rating == 4.5)
    }

    @Test("A let with a value isn't a parameter")
    func letWithAValueIsNotAParameter() {
        let product = Product.sample(name: "Lamp")

        #expect(product.kind == "physical")
        #expect(product.name == "Lamp")
    }

    @Test("Computed, static and observed properties are handled as the memberwise initializer does")
    func computedStaticAndObservedPropertiesAreHandledLikeTheMemberwiseInitializer() {
        let counter = Counter.sample(value: 3)

        #expect(counter.value == 3)
        #expect(counter.doubled == 6)
        #expect(Counter.limit == 10)
    }

    @Test("Samples have different UUID ids and whole-number ids")
    func samplesHaveDistinctIDs() throws {
        let products = Product.samples(3)
        let orders = Order.samples(3)

        let productIDs = products.map(\.id)
        let expectedProductIDs = try ["1", "2", "3"].map { number in
            try #require(UUID(uuidString: "00000000-0000-0000-0000-00000000000" + number))
        }
        let orderNumbers = orders.map(\.number)
        let expectedOrderNumbers = [1, 2, 3]
        let smallNumbers = orders.map(\.small)
        let expectedSmallNumbers: [Int8] = [1, 2, 3]
        let largeNumbers = orders.map(\.large)
        let expectedLargeNumbers: [UInt64] = [1, 2, 3]
        #expect(productIDs == expectedProductIDs)
        #expect(orderNumbers == expectedOrderNumbers)
        #expect(smallNumbers == expectedSmallNumbers)
        #expect(largeNumbers == expectedLargeNumbers)
    }

    @Test("Samples are the same on every call")
    func samplesAreTheSameOnEveryCall() {
        let first = Product.samples(3)

        let second = Product.samples(3)

        #expect(first == second)
    }

    @Test("Each sample's strings name the struct and its place in the list")
    func samplesNameEachValueByItsPlace() {
        let products = Product.samples(3)

        let names = products.map(\.name)
        let expectedNames = ["Product 1", "Product 2", "Product 3"]
        let notes = Order.samples(2).map(\.note)
        let expectedNotes: [Substring] = ["Order 1", "Order 2"]
        #expect(names == expectedNames)
        #expect(notes == expectedNotes)
    }

    @Test("Samples keep a property's initial value and its SampleDefault in every element")
    func samplesKeepChosenDefaults() {
        let products = Product.samples(2)

        #expect(products.allSatisfy { product in product.stock == 5 })
        #expect(products.allSatisfy { product in product.currency == "EGP" })
        #expect(products.allSatisfy { product in product.kind == "physical" })
    }

    @Test("Samples keep the default of every other type, as sample() does")
    func samplesKeepOtherDefaults() {
        let products = Product.samples(2)
        let defaults = Defaults.samples(2)

        #expect(products.allSatisfy { product in product.price == 0 && product.tags.isEmpty })
        #expect(products.allSatisfy { product in product.seller == Seller.sample() })
        #expect(defaults.allSatisfy { value in value.ratio == 0 && !value.isActive })
        #expect(defaults.allSatisfy { value in value.note == nil && value.prices.isEmpty && value.sizes.isEmpty })
        #expect(defaults.allSatisfy { value in value.createdAt == Date(timeIntervalSince1970: 0) })
        #expect(defaults.allSatisfy { value in value.link == URL(string: "https://example.com") })
    }

    @Test("Zero samples, or fewer, is an empty list", arguments: [0, -1])
    func zeroSamplesIsEmpty(count: Int) {
        let products = Product.samples(count)

        #expect(products.isEmpty)
    }

    @Test("Samples of a struct with nothing to number are its sample, repeated")
    func samplesWithNothingToNumberRepeatTheSample() {
        let settings = Setting.samples(2)

        let expected = [Setting.sample(), Setting.sample()]
        #expect(settings == expected)
    }
}

/// A struct with one stored property of each type that has a fixed default.
@Sample
struct Defaults {
    let name: String
    let count: Int
    let ratio: Double
    let price: Decimal
    let isActive: Bool
    let note: String?
    let tags: [String]
    let prices: [String: Decimal]
    let sizes: Set<Int>
    let createdAt: Date
    let id: UUID
    let link: URL
}

/// A struct whose sample a product's sample uses, with a default of its own.
///
/// Conformances:
/// - `Equatable`, so a test can compare a product's seller with a seller's sample.
@Sample
struct Seller: Equatable {
    let name: String
    @SampleDefault(4.5) let rating: Double
}

/// A struct with a property of each kind `@Sample` treats on its own.
///
/// Conformances:
/// - `Equatable`, so a test can compare a whole sample with the value it expects.
@Sample
struct Product: Equatable {
    let id: UUID
    let name: String
    let price: Decimal
    let tags: [String]
    // `var` because `@Sample` treats a `var` with a default as a kind of its own.
    var stock: Int = 5
    @SampleDefault("EGP") let currency: String
    let seller: Seller
    let kind = "physical"

    var isFree: Bool {
        price == 0
    }
}

/// A struct with a whole-number id of each width and a `Substring`, which a list of samples
/// numbers too.
@Sample
struct Order {
    let number: Int
    let small: Int8
    let large: UInt64
    let note: Substring
}

/// A struct with no property a list of samples numbers.
///
/// Conformances:
/// - `Equatable`, so a test can compare its samples with its sample.
@Sample
struct Setting: Equatable {
    let isEnabled: Bool
    let ratio: Double
}

/// A struct with the properties its memberwise initializer leaves out: a static one and a computed
/// one. An observed property is stored, so it stays.
@Sample
struct Counter {
    static let limit = 10

    var value: Int {
        didSet {
            print(value)
        }
    }

    var doubled: Int {
        value * 2
    }
}

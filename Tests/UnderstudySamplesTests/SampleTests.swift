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
        let free = Product.sample(
            price: 0,
            tags: tags
        )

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

    @Test("A sample changes one field deep inside a value")
    func sampleChangesOneFieldDeepInsideAValue() {
        let product = Product.sample(
            seller: .sample(name: "Ada")
        )

        let expectedSeller = Seller(name: "Ada", rating: 4.5)
        #expect(product.seller == expectedSeller)
        #expect(product.price == Product.sample().price)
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

    @Test("A SampleDefault written over several lines keeps its text, indentation included")
    func defaultsOverSeveralLinesKeepTheirText() {
        #expect(Receipt.sample().footer == "Thank you\n\n  Come again")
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

    @Test("Samples count the places in every whole-number width")
    func samplesCountThePlacesInEveryWidth() {
        let widths = Widths.samples(3)

        let places = [1, 2, 3]
        #expect(widths.map { width in Int(width.short) } == places)
        #expect(widths.map { width in Int(width.medium) } == places)
        #expect(widths.map { width in Int(width.long) } == places)
        #expect(widths.map { width in Int(width.unsigned) } == places)
        #expect(widths.map { width in Int(width.tiny) } == places)
        #expect(widths.map { width in Int(width.unsignedShort) } == places)
        #expect(widths.map { width in Int(width.unsignedMedium) } == places)
    }

    @Test("A small whole number wraps past its largest value instead of trapping")
    func smallWholeNumbersWrapPastTheirLargestValue() {
        let orders = Order.samples(129)
        let widths = Widths.samples(257)

        #expect(orders[126].small == 127)
        #expect(orders[127].small == Int8.min)
        #expect(orders[128].small == -127)
        #expect(widths[254].tiny == 255)
        #expect(widths[255].tiny == 0)
        #expect(widths[256].tiny == 1)
    }

    @Test("Samples keep the default of an optional id or string")
    func samplesKeepTheDefaultOfAnOptional() {
        let drafts = Draft.samples(2)

        #expect(drafts.allSatisfy { draft in draft.id == nil && draft.title == nil })
    }

    @Test("Samples number a type written with its module, such as Swift.Int or Foundation.UUID")
    func samplesNumberATypeWrittenWithItsModule() {
        let drafts = Draft.samples(2)

        let revisions = [1, 2]
        let authors = ["Draft 1", "Draft 2"]
        let references = [SampleValues.uuid(numbered: 1), SampleValues.uuid(numbered: 2)]
        #expect(drafts.map(\.revision) == revisions)
        #expect(drafts.map(\.author) == authors)
        #expect(drafts.map(\.reference) == references)
        #expect(Draft.sample().reference == SampleValues.uuid(numbered: 0))
    }

    @Test("Samples of a struct written in backticks name it without them")
    func samplesOfABacktickedStructNameItWithoutBackticks() {
        let tickets = Ticket.samples(2)

        let names = ["Ticket 1", "Ticket 2"]
        #expect(tickets.map(\.name) == names)
    }

    @Test("Samples still count places when the struct has a property named stride")
    func samplesCountPlacesBesideAPropertyNamedStride() {
        let tickets = Ticket.samples(2)

        let strides = [1, 2]
        #expect(tickets.map(\.stride) == strides)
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

/// A struct whose default is a string over several lines, with an empty line and an indented one.
@Sample
struct Receipt {
    @SampleDefault(
        """
        Thank you

          Come again
        """
    )
    let footer: String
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
    // Default because that kind is the case under test.
    var stock: Int = 5
    @SampleDefault("EGP") let currency: String
    let seller: Seller
    // Default because `@Sample` leaves a `let` with a default out of the sample.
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

/// A struct with each whole-number width `Order` leaves out, which a list of samples numbers too.
@Sample
struct Widths {
    let short: Int16
    let medium: Int32
    let long: Int64
    let unsigned: UInt
    let tiny: UInt8
    let unsignedShort: UInt16
    let unsignedMedium: UInt32
}

/// A struct with optional values, which a list of samples leaves as they are, and values whose
/// types name their module, which it numbers.
@Sample
struct Draft {
    let id: UUID?
    let title: String?
    let revision: Swift.Int
    let author: Swift.String
    let reference: Foundation.UUID
}

/// A struct whose name is written in backticks, with a property named like the function
/// `samples(_:)` calls to count places.
@Sample
struct `Ticket` {
    let name: String
    let stride: Int
}

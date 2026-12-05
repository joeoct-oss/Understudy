//
//  EnumSampleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySamples

/// What a test gets from `@Sample` on an enum: a fixed case in one call, with a value for each of
/// its associated values, and a struct that holds the enum builds its own sample with it.
@Suite("Enum samples")
struct EnumSampleTests {
    @Test("An enum's sample is its first case, and takes no parameters")
    func enumSampleIsTheFirstCase() {
        let makeSample: () -> Shipping = Shipping.sample

        let shipping = makeSample()

        #expect(shipping == .standard)
    }

    @Test("The case marked @SampleCase is the sample, in place of the first case")
    func markedCaseIsTheSample() {
        let checkout = Checkout.sample()
        let theme = Theme.sample()

        #expect(checkout == .paid(receiptNumber: "", amount: 0))
        #expect(theme == .dark)
    }

    @Test("A case marked @available, or inside #if, is skipped for the next case")
    func unavailableOrConditionalCaseIsSkipped() {
        let state = Release.sample()

        #expect(state == .ready)
    }

    @Test("Labelled and unlabelled associated values get the default of their type")
    func associatedValuesGetDefaults() {
        let payment = Payment.sample()

        let noTags: [String] = []
        let expected = Payment.card(
            "",
            expiry: Date(timeIntervalSince1970: 0),
            amount: 0,
            note: nil,
            tags: noTags
        )
        #expect(payment == expected)
    }

    @Test("An associated value's own default is its sample value")
    func associatedValuesOwnDefaultIsItsSampleValue() {
        let delivery = Delivery.sample()

        #expect(delivery == .scheduled(days: 3, isExpress: false))
    }

    @Test("An associated value whose type has Sample gets that type's sample")
    func nestedSampleInAssociatedValue() {
        let refund = Refund.sample()

        #expect(refund == .requested(Shipping.sample(), reason: ""))
    }

    @Test("A struct with an enum property builds its sample with the enum's sample")
    func structPropertyUsesEnumSample() {
        let parcel = Parcel.sample()

        #expect(parcel.shipping == .standard)
        #expect(parcel.payment == Payment.sample())
    }

    @Test("An indirect case, or one that holds the enum itself, is skipped for the next case")
    func recursiveCaseIsSkipped() {
        let formula = Formula.sample()
        let chain = Chain.sample()
        let list = NumberList.sample()

        #expect(formula == .number(0))
        #expect(chain == .end)
        #expect(list == .empty)
    }

    @Test("A case with a generic value of the enum is skipped, and one of another type is not")
    func genericValueOfTheEnumIsSkipped() {
        let tree = Tree.sample()
        let pallet = Pallet.sample()

        #expect(tree == .leaf)
        guard case .loaded(let box) = pallet else {
            Issue.record("Pallet.sample() is \(pallet), not .loaded")
            return
        }
        #expect(box.items.isEmpty)
    }

    @Test("A type nested in the enum, or named like it inside another type, isn't the enum")
    func nestedTypeNamedLikeTheEnumIsNotTheEnum() {
        let lookup = Lookup.sample()
        let shelf = Shelf.sample()

        #expect(lookup == .found(Lookup.Entry.sample()))
        #expect(shelf == .stocked(Warehouse.Shelf.sample()))
    }

    @Test("In an indirect enum, a case with a value of another Sample type is skipped, since it may hold the enum")
    func indirectCaseWithAnotherSampleTypeIsSkipped() {
        let carrier = Carrier.sample()
        let crate = Crate.sample()

        #expect(carrier == .none)
        #expect(crate.carrier == .none)
    }

    @Test("A case whose values have fixed defaults, optionals or lists is not skipped, even in an indirect enum")
    func optionalOrListOfTheEnumIsNotSkipped() {
        let folder = Folder.sample()

        let noChildren: [Folder] = []
        #expect(folder == .branch(parent: nil, children: noChildren))
    }
}

/// An enum with plain cases.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Shipping: Equatable {
    case standard
    case express
}

/// An enum whose second case is marked as its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Checkout: Equatable {
    case cart
    @SampleCase case paid(receiptNumber: String, amount: Decimal)
    case failed(reason: String)
}

/// An enum whose last case is marked as its sample, with the mark written with its module's name.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Theme: Equatable {
    case light
    @UnderstudySamples.SampleCase case dark
}

/// An enum whose first case has labelled and unlabelled values of types with fixed defaults.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Payment: Equatable {
    case card(_ number: String, expiry: Date, amount: Decimal, note: String?, tags: [String])
    case cash
}

/// An enum whose first case gives its values defaults of its own.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Delivery: Equatable {
    case scheduled(days: Int = 3, isExpress: Bool)
    case pickup
}

/// An enum whose first case holds another enum with `@Sample`.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Refund: Equatable {
    case requested(Shipping, reason: String)
    case declined
}

/// A struct whose properties are enums with `@Sample`, and no `@SampleDefault`.
@Sample
struct Parcel {
    let id: UUID
    let shipping: Shipping
    let payment: Payment
}

/// An enum whose first case is `indirect`, so the second is its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Formula: Equatable {
    indirect case negated(Formula)
    case number(Int)
}

/// An enum whose first case holds the enum by name, so the second is its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
indirect enum Chain: Equatable {
    case link(Chain)
    case end
}

/// An enum whose first case holds the enum as `Self`, so the second is its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
indirect enum NumberList: Equatable {
    case node(Int, next: Self)
    case empty
}

/// An enum whose first case holds an optional and a list of the enum, which default to `nil` and
/// empty, so that case is its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
indirect enum Folder: Equatable {
    case branch(parent: Folder?, children: [Folder])
    case leaf
}

/// An `indirect` enum whose first case holds a struct that holds the enum, so the second is its
/// sample, and `Crate.sample()` finishes.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
indirect enum Carrier: Equatable {
    case full(Crate)
    case none
}

/// A struct that holds an enum whose first case holds the struct.
///
/// Conformances:
/// - `Equatable`, so `Carrier` can be `Equatable`.
@Sample
struct Crate: Equatable {
    let carrier: Carrier
}

/// An enum whose first case is unavailable and whose second exists only in debug builds, so the
/// third is its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Release: Equatable {
    @available(*, unavailable)
    case withdrawn
    #if DEBUG
        case preview
    #endif
    case ready
}

/// A list a case can hold, of any element type.
@Sample
struct Box<Element> {
    let items: [Element]
}

// Equatable when its elements are, so `Tree`, which holds a box of trees, can be `Equatable`.
extension Box: Equatable where Element: Equatable { }

/// An enum whose first case holds a box of the enum, so the second is its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Tree: Equatable {
    case boxed(Box<Self>)
    case leaf
}

/// An enum whose first case holds a box of another enum, so that case is its sample.
@Sample
enum Pallet {
    case loaded(Box<Shipping>)
    case empty
}

/// An enum whose first case holds a type nested in the enum, so that case is its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Lookup: Equatable {
    case found(Lookup.Entry)
    case missing

    /// What a lookup finds.
    ///
    /// Conformances:
    /// - `Equatable`, so `Lookup` can be `Equatable`.
    @Sample
    struct Entry: Equatable {
        let name: String
    }
}

/// A namespace with a type named like the `Shelf` enum.
enum Warehouse {
    /// A shelf of a warehouse, which isn't the `Shelf` enum.
    ///
    /// Conformances:
    /// - `Equatable`, so `Shelf` can be `Equatable`.
    @Sample
    struct Shelf: Equatable {
        let label: String
    }
}

/// An enum whose first case holds a type of the same name inside another type, so that case is
/// its sample.
///
/// Conformances:
/// - `Equatable`, so a test can compare its sample with the case it expects.
@Sample
enum Shelf: Equatable {
    case stocked(Warehouse.Shelf)
    case bare
}

//
//  EquatableParentTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// The spy `@GenerateSpies` writes next to a protocol that inherits `Equatable` or `Hashable`:
/// equality and hashing by the spy's identity, on a class, an actor and under a global actor.
@Suite("Protocol spies for Equatable and Hashable parents")
struct EquatableParentTests {
    @Test("A spy equals only itself, not another spy with the same answers")
    func spyEqualsOnlyItself() {
        let first = PriceSpy(amount: 3)
        let second = PriceSpy(amount: 3)

        #expect(isEqual(first, first))
        #expect(!isEqual(first, second))
    }

    @Test("A set of three spies with one repeated has two members")
    func spyHashesByIdentity() {
        let checking = CoinpurseSpy(id: UUID(), owner: "ana")
        let savings = CoinpurseSpy(id: UUID(), owner: "ana")

        let purses: Set = [checking, savings, checking]

        #expect(purses.count == 2)
        #expect(purses.contains(checking))
        #expect(purses.contains(savings))
        #expect(hashValue(of: checking) == hashValue(of: checking))
    }

    @Test("An actor spy's == and hash(into:) are called from outside the actor, with no await")
    func actorSpyConformsNonisolated() {
        let first = CashierSpy()
        let second = CashierSpy()

        let branches: Set = [first, second, first]

        #expect(branches.count == 2)
        #expect(isEqual(first, first))
        #expect(!isEqual(first, second))
    }

    @Test("A main-actor spy's == and hash(into:) are called off the main actor")
    @MainActor
    func mainActorSpyConformsNonisolated() async {
        let first = RibbonSpy()
        let second = RibbonSpy()

        let ribbons = [first, second, first]
        let count = await Task.detached { Set(ribbons).count }.value

        #expect(count == 2)
        #expect(first.label() == "")
    }

    @Test("A protocol inheriting a spied parent and Hashable forwards to the parent's spy and is Hashable")
    func withSpiedParentAndHashable() {
        let parent = AccountSpy(id: UUID(), balance: 9)
        let child = TaggedAccountSpy(account: parent, tag: "travel")
        let other = TaggedAccountSpy(account: parent, tag: "travel")

        let tagged: Set = [child, other, child]

        #expect(tagged.count == 2)
        #expect(child.balance() == 9)
        #expect(parent.balanceSpy.callCount == 1)
        #expect(child.tag() == "travel")
    }

    @Test("A generic spy of a Hashable protocol with an associated type hashes by identity")
    func genericSpyHashesByIdentity() {
        let first = ShelfSpy<Int>()
        let second = ShelfSpy<Int>()

        let shelves: Set = [first, second, first]

        #expect(shelves.count == 2)
        #expect(first.first() == nil)
    }

    @Test("A main-actor Hashable and Identifiable protocol with an associated type has a generic spy")
    @MainActor
    func mainActorGenericSpyHashesByIdentity() {
        let first = PantrySpy<String>()
        let second = PantrySpy<String>()

        let pantries: Set = [first, second, first]

        #expect(pantries.count == 2)
        #expect(first.id != second.id)
        #expect(first.first() == nil)
    }

    @Test("A protocol that names Swift.Equatable and Swift.Hashable equals and hashes by identity")
    func moduleQualifiedParentsHashByIdentity() {
        let first = ReceiptSpy(total: 5)
        let second = ReceiptSpy(total: 5)

        let receipts: Set = [first, second, first]

        #expect(receipts.count == 2)
        #expect(isEqual(first, first))
        #expect(!isEqual(first, second))
    }

    @Test("A protocol naming each parent with and without its module equals and hashes by identity")
    func repeatedParentsHashByIdentity() {
        let first = PricetagSpy(amount: 4)
        let second = PricetagSpy(amount: 4)

        let pricetags: Set = [first, second, first]

        #expect(pricetags.count == 2)
        #expect(isEqual(first, first))
        #expect(!isEqual(first, second))
        #expect(first.amount() == 4)
    }

    @Test("An Equatable protocol that restates == gets it by identity, not spied")
    func restatedEqualityIsWrittenByIdentity() {
        let first = QuoteSpy(amount: 2)
        let second = QuoteSpy(amount: 2)

        #expect(isEqual(first, first))
        #expect(!isEqual(first, second))
        #expect(first.amount() == 2)
    }

    @Test("An Equatable protocol that restates == with __shared operands and a Swift.Bool result gets it by identity")
    func sharedEqualityIsWrittenByIdentity() {
        let first = BanknoteSpy(value: 5)
        let second = BanknoteSpy(value: 5)

        #expect(isEqual(first, first))
        #expect(!isEqual(first, second))
        #expect(first.value() == 5)
    }

    @Test("A protocol that names Equatable and Hashable together equals and hashes by identity")
    func equatableAndHashableTogetherHashByIdentity() {
        let first = GiftcardSpy(code: "spring")
        let second = GiftcardSpy(code: "spring")

        let giftcards: Set = [first, second, first]

        #expect(giftcards.count == 2)
        #expect(!isEqual(first, second))
        #expect(first.code() == "spring")
    }

    @Test("A Hashable protocol that restates == and hash(into:) gets them by identity, not spied")
    func restatedIdentityMembersAreWrittenByIdentity() {
        let first = LedgerbookSpy(total: 4)
        let second = LedgerbookSpy(total: 4)

        let books: Set = [first, second, first]

        #expect(books.count == 2)
        #expect(!isEqual(first, second))
        #expect(first.total() == 4)
    }

    @Test("A restated == with borrowed operands and a hash(into:) that returns Void are written by identity")
    func borrowedAndVoidRestatementsAreWrittenByIdentity() {
        let first = DaybookSpy(total: 6)
        let second = DaybookSpy(total: 6)

        let books: Set = [first, second, first]

        #expect(books.count == 2)
        #expect(!isEqual(first, second))
        #expect(first.total() == 6)
    }

    @Test("A Hashable protocol's own hash(into:) overload stays a requirement the spy answers")
    func hashOverloadStaysARequirement() {
        let first = TaglineSpy(hash: 7)
        let second = TaglineSpy(hash: 7)

        let taglines: Set = [first, second, first]

        #expect(taglines.count == 2)
        #expect(first.hash(into: "sale") == 7)
        #expect(first.hashSpy.callCount == 1)
    }

    @Test("A child of a Hashable protocol that names Hashable again is Hashable and forwards to its parent")
    func childOfHashableIsHashableThroughItsParent() {
        let parent = CoinpurseSpy(id: UUID(), owner: "ana")
        let child = SharedCoinpurseSpy(coinpurse: parent, partner: "sam")
        let other = SharedCoinpurseSpy(coinpurse: parent, partner: "sam")

        let joint: Set = [child, other, child]

        #expect(joint.count == 2)
        #expect(!isEqual(child, other))
        #expect(child.owner == "ana")
    }
}

/// Whether two values are equal through `Equatable`, where their spy's own type isn't named, so
/// the test proves the conformance itself.
private func isEqual<Value: Equatable>(_ first: Value, _ second: Value) -> Bool {
    first == second
}

/// A value's hash through `Hashable`, where its spy's own type isn't named.
private func hashValue<Value: Hashable>(of value: Value) -> Int {
    // `var` because hashing writes into it.
    var hasher = Hasher()
    value.hash(into: &hasher)
    return hasher.finalize()
}

/// An `Equatable` protocol, whose spy equals only itself.
@GenerateSpies
private protocol Price: Equatable {
    func amount() -> Int
}

/// A `Hashable` and `Identifiable` protocol, whose spy hashes by identity and spies its `id`.
@GenerateSpies
private protocol Coinpurse: Identifiable, Hashable {
    var id: UUID { get }
    var owner: String { get }
}

/// A child of `Coinpurse` that names `Hashable` again, which its spy needs to write `==` and
/// `hash(into:)`.
@GenerateSpies
private protocol SharedCoinpurse: Coinpurse, Hashable {
    func partner() -> String
}

/// A protocol with a spied parent and `Hashable`, so its spy forwards and hashes.
@GenerateSpies
private protocol TaggedAccount: Account, Hashable {
    func tag() -> String
}

/// An actor protocol whose `==` and `hash(into:)` are called off the actor.
@GenerateSpies
private protocol Cashier: Actor, Hashable {
    func open()
}

/// A main-actor protocol whose `==` and `hash(into:)` are called off the main actor.
@GenerateSpies
@MainActor
private protocol Ribbon: Hashable {
    func label() -> String
}

/// A `Hashable` protocol with an associated type, whose spy is generic.
@GenerateSpies
private protocol Shelf: Hashable {
    associatedtype Item

    func first() -> Item?
}

/// A main-actor `Hashable` and `Identifiable` protocol with an associated type, whose generic spy
/// is identified, equal and hashed by its object. Internal rather than private, so its spy is
/// written with an access level.
@GenerateSpies
@MainActor
protocol Pantry: Hashable, Identifiable {
    associatedtype Item

    func first() -> Item?
}

/// A protocol that names `Equatable` and `Hashable` twice each, with and without their module.
@GenerateSpies
private protocol Pricetag: Equatable, Swift.Hashable, Swift.Equatable, Hashable {
    func amount() -> Int
}

/// A protocol that names `Equatable` and `Hashable` with their module.
@GenerateSpies
private protocol Receipt: Swift.Equatable, Swift.Hashable {
    func total() -> Int
}

/// An `Equatable` protocol that restates `==`, which its spy writes by identity rather than spies.
@GenerateSpies
private protocol Quote: Equatable {
    static func == (left: Self, right: Self) -> Bool
    func amount() -> Int
}

/// An `Identifiable` protocol that declares its own `id`, the spied parent of `TaggedAccount`.
@GenerateSpies
private protocol Account: Identifiable {
    var id: UUID { get }

    func balance() -> Int
}

/// A `Hashable` protocol that restates `==` and `hash(into:)`, which its spy writes by identity
/// rather than spies.
@GenerateSpies
private protocol Ledgerbook: Hashable {
    static func == (left: Self, right: Self) -> Bool
    func hash(into hasher: inout Hasher)
    func total() -> Int
}

/// A `Hashable` protocol that restates `==` as the standard library spells it, with borrowed
/// operands, and `hash(into:)` with its `Swift.Void` result spelled out.
@GenerateSpies
private protocol Daybook: Hashable {
    static func == (left: borrowing Self, right: borrowing Self) -> Bool
    func hash(into hasher: inout Swift.Hasher) -> Swift.Void
    func total() -> Int
}

/// An `Equatable` protocol that restates `==` with `__shared` operands and a `Swift.Bool` result.
@GenerateSpies
private protocol Banknote: Equatable {
    static func == (left: __shared Self, right: __shared Self) -> Swift.Bool
    func value() -> Int
}

/// A protocol that names `Equatable` and `Hashable` together, and restates `hash(into:)` with a
/// bare `Void` result.
@GenerateSpies
private protocol Giftcard: Equatable, Hashable {
    // swift-format-ignore: NoVoidReturnOnFunctionSignature
    // swiftlint:disable:next redundant_void_return - the bare Void is the spelling this tests
    func hash(into hasher: inout Hasher) -> Void
    func code() -> String
}

/// A `Hashable` protocol with its own `hash(into:)` overload, which isn't `Hashable`'s and so stays
/// a requirement its spy answers.
@GenerateSpies
private protocol Tagline: Hashable {
    func hash(into prefix: String) -> Int
}

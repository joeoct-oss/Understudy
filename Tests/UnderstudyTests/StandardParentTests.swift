//
//  StandardParentTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// The spy `@GenerateSpies` writes next to a protocol that inherits a standard library protocol
/// a spy satisfies by itself, such as `Identifiable`: an object identity when the protocol declares
/// no `id`, and a spied `id` when it does, on a class, an actor and under a global actor.
/// `Equatable` and `Hashable` are in `EquatableParentTests`.
@Suite("Protocol spies for standard library parents")
struct StandardParentTests {
    @Test("An Identifiable protocol with no id gives each spy its own object identity")
    func identifiableWithNoIDUsesObjectIdentity() {
        let checking = LedgerSpy()
        let savings = LedgerSpy()

        let checkingIdentity = identity(of: checking)

        #expect(checkingIdentity == ObjectIdentifier(checking))
        #expect(checkingIdentity == identity(of: checking))
        #expect(checkingIdentity != identity(of: savings))
    }

    @Test("An id the Identifiable protocol declares is answered and recorded by its spy")
    func identifiableWithIDSpiesIt() {
        let first = UUID()
        let second = UUID()
        let account = AccountSpy(id: first, balance: 120)

        let answered = identity(of: account)
        account.idSpy.willReturn(second)
        let changed = identity(of: account)

        #expect(answered == first)
        #expect(changed == second)
        #expect(account.idSpy.getCount == 2)
        #expect(account.balance() == 120)
    }

    @Test("An actor spy's id is read off the actor, with no await, and still recorded")
    func actorIdentifiableReadsIDNonisolated() async {
        let first = UUID()
        let vault = VaultSpy(id: first)

        let answered = identity(of: vault)
        let balance = await vault.balance()

        #expect(answered == first)
        #expect(vault.idSpy.getCount == 1)
        #expect(balance == 0)
        #expect(identity(of: VaultSpy(id: first)) == answered)
    }

    @Test("An actor protocol with no id gives its spy the actor's object identity")
    func actorIdentifiableWithNoIDUsesObjectIdentity() {
        let teller = TellerSpy()

        #expect(identity(of: teller) == ObjectIdentifier(teller))
        #expect(identity(of: teller) != identity(of: TellerSpy()))
    }

    @Test("A main-actor spy's id is read off the main actor and recorded")
    @MainActor
    func mainActorIdentifiableReadsIDNonisolated() async {
        let first = UUID()
        let row = AccountRowSpy(id: first, title: "Checking")

        let answered = await Task.detached { identity(of: row) }.value

        #expect(answered == first)
        #expect(row.idSpy.getCount == 1)
        #expect(row.title() == "Checking")
    }

    @Test("A main-actor spy reads an id of an associated type off the main actor; other types needn't be Sendable")
    @MainActor
    func mainActorGenericIdentityReadsIDNonisolated() async {
        let first = UUID()
        let cell = AccountCellSpy<UUID, Statement>(id: first)

        let answered = await Task.detached { identity(of: cell) }.value

        #expect(answered == first)
        #expect(cell.idSpy.getCount == 1)
        #expect(cell.model() == nil)
    }

    @Test("A Swift.Identifiable protocol with no id gives each spy its own object identity")
    func moduleIdentifiableWithNoIDUsesObjectIdentity() {
        let emblem = EmblemSpy(title: "Gold")

        #expect(identity(of: emblem) == ObjectIdentifier(emblem))
        #expect(identity(of: emblem) != identity(of: EmblemSpy(title: "Silver")))
        #expect(emblem.title() == "Gold")
    }

    @Test("A main-actor protocol with no id keeps its associated types free of Sendable")
    @MainActor
    func mainActorIdentifiableWithNoIDKeepsItsGenerics() {
        let cabinet = CabinetSpy<Statement>()

        #expect(identity(of: cabinet) == ObjectIdentifier(cabinet))
        #expect(cabinet.first() == nil)
    }

    @Test("A protocol with no id may still constrain the ID of another Identifiable type")
    func constraintOnAnotherTypesIDIsAccepted() {
        let receipts = [Receipt(id: UUID())]
        let branch = BranchSpy<Receipt>(receipts: receipts)

        #expect(branch.receipts() == receipts)
        #expect(identity(of: branch) == ObjectIdentifier(branch))
    }

    @Test("A protocol with no id may default an associated type to its own ID")
    func associatedTypeDefaultOfIDIsAccepted() {
        let turnpike = TurnpikeSpy<Int>()

        #expect(turnpike.toll() == nil)
        #expect(identity(of: turnpike) == ObjectIdentifier(turnpike))
    }

    @Test("A protocol with no id may fix an associated type to a tuple with an ID label")
    func tupleLabelNamedIDIsAccepted() {
        let coupon = CouponSpy()

        #expect(coupon.code() == nil)
        #expect(identity(of: coupon) == ObjectIdentifier(coupon))
    }

    @Test("A protocol that redeclares ID with a default and declares its id keeps ID Hashable")
    func redeclaredIDKeepsHashable() {
        let first = UUID()
        let voucher = VoucherSpy<UUID>(id: first)

        #expect(identity(of: voucher) == first)
        #expect(voucher.idSpy.getCount == 1)
    }

    @Test("A protocol whose where clause fixes ID to another associated type keeps that type Hashable")
    func aliasedIDKeepsHashable() {
        let crate = CrateSpy<Int>(id: 3)

        #expect(identity(of: crate) == 3)
        #expect(crate.idSpy.getCount == 1)
    }

    @Test("A protocol whose id names the ID it inherits keeps ID generic and Hashable")
    func inheritedIDStaysGeneric() {
        let first = UUID()
        let satchel = SatchelSpy<UUID>(id: first)

        #expect(identity(of: satchel) == first)
        #expect(satchel.idSpy.getCount == 1)
    }

    @Test("A main-actor id that names the ID it inherits is read off the main actor")
    @MainActor
    func mainActorInheritedIDReadsIDNonisolated() async {
        let kiosk = KioskSpy<NonSendableModel, Int>(id: 5, model: NonSendableModel())

        let answered = await Task.detached { identity(of: kiosk) }.value

        #expect(answered == 5)
    }

    @Test("A main-actor id that is a member of an associated type is read off the main actor")
    @MainActor
    func mainActorMemberIDReadsIDNonisolated() async {
        let shipment = ShipmentSpy<Pallet>(id: 8)

        let answered = await Task.detached { identity(of: shipment) }.value

        #expect(answered == 8)
        #expect(shipment.idSpy.getCount == 1)
    }

    @Test("A main-actor id that is a member of an associated type a where clause fixes is read off the main actor")
    @MainActor
    func mainActorAliasedMemberIDReadsIDNonisolated() async {
        let consignment = ConsignmentSpy<Pallet>(id: 9)

        let answered = await Task.detached { identity(of: consignment) }.value

        #expect(answered == 9)
        #expect(consignment.idSpy.getCount == 1)
    }

    @Test("An actor spy's settable id is read off the actor and set on it")
    func actorSettableIDIsReadAndSet() async {
        let first = UUID()
        let second = UUID()
        let expectedSets = [second]
        let lockBox = LockBoxSpy(id: first)

        let answered = identity(of: lockBox)
        await lockBox.replaceID(with: second)

        #expect(answered == first)
        #expect(lockBox.idSpy.sets == expectedSets)
    }

    @Test("A main-actor id whose type a where clause fixes to another associated type is read off the main actor")
    @MainActor
    func mainActorAliasedIdentityReadsIDNonisolated() async {
        let abacus = AbacusSpy<Int>(id: 7)

        let answered = await Task.detached { identity(of: abacus) }.value

        #expect(answered == 7)
        #expect(abacus.idSpy.getCount == 1)
    }

    @Test("A main-actor id of another type's member keeps a same-named associated type free of Sendable")
    @MainActor
    func mainActorQualifiedIdentityKeepsItsGenerics() async {
        let pigeonhole = PigeonholeSpy<Statement>(id: 4)

        let answered = await Task.detached { identity(of: pigeonhole) }.value

        #expect(answered == 4)
        #expect(pigeonhole.contents() == nil)
    }

    @Test("A protocol that inherits Identifiable, with and without its module, next to a spied parent")
    func identifiableWithAndWithoutModuleNextToParent() {
        let drawer = DrawerSpy(coins: 4)
        let purse = PurseSpy(drawer: drawer)

        #expect(identity(of: purse) == ObjectIdentifier(purse))
        #expect(purse.coins() == 4)
        #expect(drawer.coinsSpy.callCount == 1)
    }

    @Test("A child of an Identifiable protocol answers its parent's id through the parent's spy")
    func childOfIdentifiableForwardsTheID() {
        let first = UUID()
        let parent = AccountSpy(id: first, balance: 5)
        let child = SavingsAccountSpy(account: parent, rate: 3)

        let answered = identity(of: child)

        #expect(answered == first)
        #expect(parent.idSpy.getCount == 1)
        #expect(child.rate() == 3)
        #expect(child.balance() == 5)
    }
}

/// The `id` of any `Identifiable` value, read where its spy can't see the protocol that
/// declares it, so the test proves the conformance itself.
private func identity<Item: Identifiable>(of item: Item) -> Item.ID {
    item.id
}

/// An `Identifiable` protocol that declares no `id`, so its spy is identified by its object.
@GenerateSpies
private protocol Ledger: Identifiable {
    func entries() -> [Int]
}

/// A plain protocol with a spy, the parent `Purse` forwards to.
@GenerateSpies
private protocol Drawer {
    func coins() -> Int
}

/// A protocol that names `Identifiable` with and without its module next to a spied parent and
/// declares no `id`, so its spy is identified by its object.
@GenerateSpies
private protocol Purse: Identifiable, Swift.Identifiable, Drawer { }

/// An `Identifiable` protocol that declares its own `id`, which its spy answers.
@GenerateSpies
private protocol Account: Identifiable {
    var id: UUID { get }

    func balance() -> Int
}

/// A child of `Account` that names `Identifiable` again, so its spy forwards the `id` to the
/// parent's spy, and fixes the `ID` of the `id` the parent declares.
@GenerateSpies
private protocol SavingsAccount: Account, Identifiable where ID == UUID {
    func rate() -> Int
}

/// An actor protocol whose `id` is read off the actor.
@GenerateSpies
private protocol Vault: Actor, Identifiable {
    var id: UUID { get }

    func balance() -> Int
}

/// An actor protocol that declares no `id`, so its spy is identified by its object.
@GenerateSpies
private protocol Teller: Actor, Identifiable {
    func serve()
}

/// A main-actor protocol whose `id` is read off the main actor.
@GenerateSpies
@MainActor
private protocol AccountRow: Identifiable {
    var id: UUID { get }

    func title() -> String
}

/// A main-actor protocol whose `id` has an associated type, so its spy is generic, with a
/// `Sendable` key for the `nonisolated` spy of `id`, and a model the `id` doesn't use, which
/// stays free to be a type that isn't `Sendable`.
@GenerateSpies
@MainActor
private protocol AccountCell: Identifiable {
    associatedtype Key: Hashable
    associatedtype Model

    var id: Key { get }

    func model() -> Model?
}

/// A `Swift.Identifiable` protocol, written with its module, that declares no `id`.
@GenerateSpies
private protocol Emblem: Swift.Identifiable {
    func title() -> String
}

/// A main-actor protocol that declares no `id`, so its spy is identified by its object and its
/// associated type stays free to be a type that isn't `Sendable`.
@GenerateSpies
@MainActor
private protocol Cabinet: Identifiable {
    associatedtype Item

    func first() -> Item?
}

/// A protocol that declares no `id` and constrains the `ID` of another type, not its own.
@GenerateSpies
private protocol Branch: Identifiable {
    associatedtype Item: Identifiable where Item.ID == UUID

    func receipts() -> [Item]
}

/// A protocol that declares no `id` and defaults an associated type to its own `ID`, which
/// constrains nothing.
@GenerateSpies
private protocol Turnpike: Identifiable {
    associatedtype Toll = ID

    func toll() -> Toll?
}

/// A protocol that declares no `id` and fixes an associated type to a tuple with an element
/// labelled `ID`, which is no type at all.
@GenerateSpies
private protocol Coupon: Identifiable {
    associatedtype Code where Code == (ID: Int, value: String)

    func code() -> Code?
}

/// A protocol that redeclares `ID` with a default and no constraint of its own, and declares its
/// `id`, so its spy's `ID` parameter needs the `Hashable` that `Identifiable` asks of `ID`.
@GenerateSpies
private protocol Voucher: Identifiable {
    // The shape under test redeclares `Identifiable`'s own `ID`, so the name can't be longer.
    // swiftlint:disable:next type_name
    associatedtype ID = UUID

    var id: ID { get }
}

/// A protocol whose `where` clause fixes `ID` to another associated type, which its spy keeps as
/// its parameter, so that parameter needs the `Hashable` that `Identifiable` asks of `ID`.
@GenerateSpies
private protocol Crate: Identifiable where ID == Item {
    associatedtype Item

    var id: ID { get }
}

/// A protocol whose `id` names the `ID` it inherits from `Identifiable` without redeclaring it,
/// which its spy keeps as a `Hashable` parameter rather than settling it as `ObjectIdentifier`.
@GenerateSpies
private protocol Satchel: Identifiable {
    var id: ID { get }
}

/// A main-actor protocol whose `id` names the `ID` it inherits, which its spy's nonisolated `id`
/// keeps `Sendable`, next to a model it doesn't, which stays free of `Sendable`.
@MainActor
@GenerateSpies
private protocol Kiosk: Identifiable {
    associatedtype Model

    var id: ID { get }

    func model() -> Model
}

/// Something whose key can identify it, and which says nothing of the key being `Sendable`.
private protocol Manifested {
    associatedtype Key: Hashable
}

/// A main-actor protocol whose `id` is a member of its associated type, which its spy's
/// nonisolated `id` needs `Sendable`, though `Manifested` doesn't ask it to be.
@MainActor
@GenerateSpies
private protocol Shipment: Identifiable {
    associatedtype Cargo: Manifested

    var id: Cargo.Key { get }
}

/// A main-actor protocol whose `id` is a member of an associated type that its `where` clause
/// fixes to another, which its spy writes as that other one's member and needs `Sendable`.
@MainActor
@GenerateSpies
private protocol Consignment: Identifiable where Freight == Cargo {
    associatedtype Cargo: Manifested
    associatedtype Freight

    var id: Freight.Key { get }
}

/// A `Manifested` cargo keyed by an `Int`, which is `Sendable`.
private struct Pallet: Manifested {
    typealias Key = Int
}

/// A model that isn't `Sendable`, which a `Kiosk` spy takes since its `id` doesn't use it.
private final class NonSendableModel { }

/// An actor protocol whose `id` can be set, on the actor.
@GenerateSpies
private protocol LockBox: Actor, Identifiable {
    var id: UUID { get set }
}

extension LockBox {
    /// Sets the `id` on the actor, as the protocol allows.
    func replaceID(with identity: UUID) {
        id = identity
    }
}

/// An `Identifiable` value whose `ID` is the `UUID` that `Branch` asks for.
private struct Receipt: Identifiable, Equatable {
    let id: UUID
}

/// A main-actor protocol whose `id` type a `where` clause fixes to another associated type, which
/// its spy keeps generic and `Sendable`.
@GenerateSpies
@MainActor
private protocol Abacus: Identifiable {
    associatedtype Count: Hashable
    associatedtype Key: Hashable where Key == Count

    var id: Key { get }
}

/// A main-actor protocol whose `id` is a member of another type that shares the name of its
/// associated type, which stays free to be a type that isn't `Sendable`.
@GenerateSpies
@MainActor
private protocol Pigeonhole: Identifiable {
    associatedtype Model

    var id: Shelving.Model { get }

    func contents() -> Model?
}

/// A type whose `Model` member is the `id` of `Pigeonhole`.
private enum Shelving {
    /// The `id` of `Pigeonhole`.
    typealias Model = Int
}

/// A model that isn't `Sendable`, for the associated type a main-actor `id` doesn't use.
private final class Statement { }

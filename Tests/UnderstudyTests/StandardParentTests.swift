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

    @Test("A main-actor spy whose id is an associated type reads it off the main actor")
    @MainActor
    func mainActorGenericIdentityReadsIDNonisolated() async {
        let first = UUID()
        let cell = AccountCellSpy<UUID>(id: first)

        let answered = await Task.detached { identity(of: cell) }.value

        #expect(answered == first)
        #expect(cell.idSpy.getCount == 1)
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

/// An `Identifiable` protocol that declares its own `id`, which its spy answers.
@GenerateSpies
private protocol Account: Identifiable {
    var id: UUID { get }

    func balance() -> Int
}

/// A child of `Account` that names `Identifiable` again, so its spy forwards the `id` to the
/// parent's spy.
@GenerateSpies
private protocol SavingsAccount: Account, Identifiable {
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
/// `Sendable` key for the `nonisolated` spy of `id`.
@GenerateSpies
@MainActor
private protocol AccountCell: Identifiable {
    associatedtype Key: Hashable

    var id: Key { get }
}

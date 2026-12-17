//
//  GenerateADoubleNextToYourProtocolGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// The examples of the "Generate a double next to your protocol" article, as the article shows
/// them.
@Suite("Guide: generate a double next to your protocol")
struct GenerateADoubleNextToYourProtocolGuide {
    @Test("A protocol's spy takes its first answers when it is made")
    func protocolSpyTakesItsFirstAnswers() async {
        let clock = ClockSpy(now: 0)

        await clock.sleep(for: 1)

        #expect(clock.now == 0)
        #expect(clock.sleepSpy.callCount == 1)
    }

    @Test("A protocol with an associated type gets a generic spy")
    func associatedTypeGetsAGenericSpy() {
        let repository = RepositorySpy<Product>()
        repository.itemSpy.willReturn(.lamp)

        #expect(repository.item(id: 1) == .lamp)
    }

    @Test("A protocol whose associated types have where clauses gets a spy that keeps them")
    func whereClausesReachTheSpy() async throws {
        let firstPage: [Product] = [.lamp]
        let shop = ShopSpy<[Product], String>(page: firstPage)
        let page = try await shop.page(after: nil)

        #expect(page == firstPage)
        #expect(shop.product(id: 1) == nil)
    }

    @Test("A child protocol's spy answers its parent's requirements through the parent's spy")
    func childSpyAnswersThroughTheParentsSpy() {
        let child = ChildSpy(base: BaseSpy(ping: 3))
        #expect(child.ping() == 3)
        // read through the child
        #expect(child.pingSpy.callCount == 1)
    }

    @Test("An Identifiable protocol's spy answers and records the id it declares")
    func identifiableSpyAnswersItsID() {
        let accountID = UUID()
        let account = AccountSpy(id: accountID, balance: 120)
        #expect(account.id == accountID)
        #expect(account.idSpy.getCount == 1)
    }

    @Test("A Hashable protocol's spies equal only themselves, so a set keeps each once")
    func hashableSpiesEqualOnlyThemselves() {
        let checking = AccountSpy(id: UUID(), balance: 120)
        let savings = AccountSpy(id: UUID(), balance: 900)
        let accounts: Set = [checking, savings, checking]
        #expect(accounts.count == 2)
    }
}

@GenerateSpies
private protocol Clock {
    var now: Double { get }

    func sleep(for seconds: Double) async
}

/// A product in the shop.
///
/// Conformances:
/// - `Equatable`, so the repository can keep it as its item.
/// - `Sendable`, so a spy can keep it as an answer.
private enum Product: Equatable, Sendable {
    case lamp
}

@GenerateSpies
private protocol Repository {
    associatedtype Item: Equatable

    func item(id itemID: Int) -> Item?
}

/// Pages through the shop's products.
///
/// Constraints:
/// - `Page: Sequence` and `Page.Element == Product`, so a page reads as products.
/// - `Cursor: Hashable & Sendable`, in the associated type's own clause: `Hashable` so the shop
///   can key pages by their cursor, and `Sendable` so a cursor can cross into the `async` call.
/// - `ProductID == Int`, which fixes `ProductID`, so the spy has no generic parameter for it.
@GenerateSpies
private protocol Shop {
    associatedtype Page: Sequence
    where Page.Element == Product
    associatedtype Cursor
    where Cursor: Hashable & Sendable
    associatedtype ProductID where ProductID == Int

    func page(
        after cursor: Cursor?
    ) async throws -> Page
    func product(id productID: ProductID) -> Product?
}

@GenerateSpies
private protocol Base {
    func ping() -> Int
}

@GenerateSpies
private protocol Child: Base {
    func pong(_ value: String)
}

@GenerateSpies
private protocol Account: Identifiable, Hashable {
    var id: UUID { get }

    func balance() -> Decimal
}

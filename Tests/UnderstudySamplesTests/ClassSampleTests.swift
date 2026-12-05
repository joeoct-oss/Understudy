//
//  ClassSampleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySamples

/// What a test gets from `@Sample` on a class: a complete object in one call, built by the class's
/// own `init`, or by its implicit `init()` when it declares none.
@Suite("Class samples")
struct ClassSampleTests {
    @Test("A final class with one init gets a sample that calls it")
    func classSampleCallsItsOnlyInit() throws {
        let wallet = Wallet.sample(owner: "Ana")

        let zeroID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000000"))
        #expect(wallet.id == zeroID)
        #expect(wallet.owner == "Ana")
        #expect(wallet.balance == 10)
    }

    @Test("A class that can be subclassed gets a sample of its own type")
    func openClassSampleIsOfItsOwnType() {
        let animal = Animal.sample(name: "Rex")

        #expect(type(of: animal) == Animal.self)
        #expect(animal.name == "Rex")
    }

    @Test("A generic class that can be subclassed gets a sample of its own type")
    func genericClassSampleIsOfItsOwnType() {
        let carton = Carton<String>.sample(count: 3)

        #expect(type(of: carton) == Carton<String>.self)
        #expect(carton.count == 3)
    }

    @Test("A class with no init and a value for each property gets a sample that takes nothing")
    func classWithoutInitGetsASampleThatTakesNothing() {
        let makeSample: () -> Preferences = Preferences.sample

        let preferences = makeSample()

        #expect(preferences.theme == "light")
        #expect(preferences.nickname == nil)
        #expect(preferences.signature == nil)
    }

    @Test("A main actor class gets a sample a main actor test calls directly")
    @MainActor
    func mainActorClassGetsASample() {
        let screen = CartScreen.sample(title: "Cart")

        #expect(screen.title == "Cart")
    }

    @Test("Samples of a class number its init's parameters")
    func classSamplesNumberTheInitParameters() throws {
        let wallets = Wallet.samples(2)

        let expectedIDs = try ["1", "2"].map { number in
            try #require(UUID(uuidString: "00000000-0000-0000-0000-00000000000" + number))
        }
        let expectedOwners = ["Wallet 1", "Wallet 2"]
        #expect(wallets.map(\.id) == expectedIDs)
        #expect(wallets.map(\.owner) == expectedOwners)
    }
}

/// A final class whose one `init` takes another name for one property and has a default of its
/// own.
@Sample
final class Wallet {
    let id: UUID
    let owner: String
    // `var` because a wallet's balance changes as it pays, as in the plan's example class.
    private(set) var balance: Decimal

    init(id: UUID, owner: String, openingBalance: Decimal = 10) {
        self.id = id
        self.owner = owner
        self.balance = openingBalance
    }
}

/// A class meant to be subclassed, so its sample returns its own type, not `Self`.
@Sample
class Animal {
    let name: String

    init(name: String) {
        self.name = name
    }
}

/// A generic class meant to be subclassed, so its sample returns the class with its generic
/// parameter.
@Sample
class Carton<Content> {
    let count: Int

    init(count: Int) {
        self.count = count
    }
}

/// A final class with no `init`, whose properties each have a value of their own.
@Sample
final class Preferences {
    static let defaultTheme = "light"
    let theme = Preferences.defaultTheme
    // `var` because an optional `var` starts as `nil`, which is its value for the implicit init;
    // two names share one type, which Swift writes on the last name only.
    var nickname, signature: String?
}

/// A final class isolated to the main actor, like a view model.
@Sample
@MainActor
final class CartScreen {
    let title: String

    init(title: String) {
        self.title = title
    }
}

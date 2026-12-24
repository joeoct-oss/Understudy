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

    @Test("A subclass without @Sample gets its parent's sample, of its parent's type")
    func subclassGetsItsParentsSample() {
        let animal = Puppy.sample(name: "Rex")
        let animals = Puppy.samples(2)

        #expect(type(of: animal) == Animal.self)
        #expect(animals.count == 2)
        #expect(animals.allSatisfy { element in type(of: element) == Animal.self })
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

    @Test("A class with no init and a property wrapper that starts itself gets a sample")
    func classWithWrappedPropertyGetsASample() {
        let scoreboard = Scoreboard.sample()

        #expect(scoreboard.points == 0)
    }

    @Test("A class whose init parameter is named after the class gets a sample that builds it")
    func classWithItsNameAsAParameterGetsASample() {
        let gauge = Gauge.sample(Gauge: 4)

        #expect(gauge.level == 4)
    }

    @Test("A class whose init ignores several parameters passes on the value the test gives each")
    func classIgnoringSeveralParametersGetsASample() {
        let dial = Dial.sample(count: 1, Count: 2, default: 3, let: 4, ignoredCount: 5)

        #expect(dial.reading == 5)
    }

    // Raw identifiers came in Swift 6.2; an older compiler skips this block without reading it.
    #if compiler(>=6.2)
        @Test("A class whose init labels are raw identifiers gets a sample that passes each on")
        func classWithRawIdentifierLabelsGetsASample() {
            let ruler = Ruler.sample(`item count`: 3, `page size`: 9)

            #expect(ruler.count == 3)
        }
    #endif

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

/// A subclass of a `@Sample` class, without `@Sample` of its own, which inherits its parent's
/// `init` and so its sample.
final class Puppy: Animal { }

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
    // Default because `@Sample` leaves a property with a default out of the sample.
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

/// A property wrapper whose own `init()` gives the property its first value.
@propertyWrapper
struct StartsAtZero {
    // `var` because a property wrapper's wrapped value is set through the property.
    // Default because the class under test gets its value from the wrapper's own default.
    var wrappedValue = 0
}

/// A final class with no `init`, whose one property gets its value from its wrapper.
@Sample
final class Scoreboard {
    // `var` because a property wrapper can only wrap a `var`.
    @StartsAtZero var points: Int
}

/// A final class whose `init` names its parameter after the class, so the parameter hides the class
/// inside the body of the sample that takes it.
@Sample
final class Gauge {
    let level: Int

    // The parameter is named after the class on purpose, the shape under test, so
    // identifier_name is off.
    // swiftlint:disable:next identifier_name
    init(Gauge: Int) {
        level = Gauge
    }
}

/// A final class whose `init` ignores two parameters whose labels differ only in case and two
/// labeled with keywords, and reads a fifth, in backticks, named like the name `sample(...)`
/// would give the first, so each needs a name of its own.
@Sample
final class Dial {
    let reading: Int

    init(count _: Int, Count _: Int, `default` _: Int, `let` _: Int, `ignoredCount`: Int) {
        reading = ignoredCount
    }
}

#if compiler(>=6.2)
    /// A final class whose `init` labels are raw identifiers, which a call must keep in backticks:
    /// one it reads and one it ignores.
    @Sample
    final class Ruler {
        let count: Int

        init(`item count` count: Int, `page size` _: Int) {
            self.count = count
        }
    }
#endif

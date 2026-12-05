//
//  InitSampleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySamples

/// What a test gets from `@Sample` on a struct that declares its own `init`: a complete value in
/// one call, built by that `init`, where the test names only the values it is about.
@Suite("Samples of structs with their own init")
struct InitSampleTests {
    @Test("A struct with its own init gets a sample that calls it")
    func structWithOwnInitGetsASample() throws {
        let account = Account.sample(email: "ana@example.com")

        let zeroID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000000"))
        #expect(account.id == zeroID)
        #expect(account.email == "ana@example.com")
    }

    @Test("A parameter's own default value is the sample's default")
    func initDefaultIsKept() {
        let account = Account.sample()

        #expect(account.balance == 10)
    }

    @Test("With several inits, the sample calls the one marked @SampleInit")
    func markedInitIsChosen() {
        let temperature = Temperature.sample(kelvin: 300)

        #expect(temperature.kelvin == 300)
        #expect(temperature.source == "kelvin")
    }

    @Test("SampleDefault on a property sets the init parameter of that name")
    func sampleDefaultReachesInitParameter() {
        let price = Price.sample()

        #expect(price.currency == "EGP")
        #expect(price.amount == 0)
    }

    @Test("A parameter with no label is passed by the name its init reads it with")
    func unlabeledParameterIsNamedByItsInnerName() {
        let label = Label.sample(text: "Lamp", for: "shelf")

        #expect(label.text == "Lamp")
        #expect(label.owner == "shelf")
    }

    @Test("Samples number the init's parameters and keep the init's own defaults")
    func samplesNumberTheInitParameters() throws {
        let accounts = Account.samples(2)

        let expectedIDs = try ["1", "2"].map { number in
            try #require(UUID(uuidString: "00000000-0000-0000-0000-00000000000" + number))
        }
        let expectedEmails = ["Account 1", "Account 2"]
        let expectedBalances: [Decimal] = [10, 10]
        #expect(accounts.map(\.id) == expectedIDs)
        #expect(accounts.map(\.email) == expectedEmails)
        #expect(accounts.map(\.balance) == expectedBalances)
    }
}

/// A struct whose one `init` takes another name for one property and has a default of its own.
@Sample
struct Account {
    let id: UUID
    let email: String
    let balance: Decimal

    init(id: UUID, email: String, openingBalance: Decimal = 10) {
        self.id = id
        self.email = email
        self.balance = openingBalance
    }
}

/// A struct with two `init`s, which marks the one its sample calls and records which one built it.
@Sample
struct Temperature {
    let kelvin: Double
    let source: String

    init(celsius: Double) {
        kelvin = celsius + 273.15
        source = "celsius"
    }

    @SampleInit
    init(kelvin: Double) {
        self.kelvin = kelvin
        source = "kelvin"
    }
}

/// A struct whose `init` takes a property that has a `@SampleDefault`.
@Sample
struct Price {
    @SampleDefault("EGP") let currency: String
    let amount: Decimal

    init(amount: Decimal, currency: String) {
        self.amount = amount
        self.currency = currency
    }
}

/// A struct whose `init` takes one value with no label and one with a label and another name.
@Sample
struct Label {
    let text: String
    let owner: String

    init(_ text: String, for owner: String) {
        self.text = text
        self.owner = owner
    }
}

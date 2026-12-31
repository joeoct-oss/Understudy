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
        let label = Label.sample(text: "Lamp", for: "rack")

        #expect(label.text == "Lamp")
        #expect(label.owner == "rack")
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

    @Test("A parameter the init ignores is passed by its label")
    func ignoredParameterIsPassedByItsLabel() {
        let badge = Badge.sample(rating: 5, title: "Gold")

        #expect(badge.title == "Gold")
    }

    @Test("A consuming or borrowing parameter gets its type's default and its number in a list")
    func parameterWithASpecifierGetsItsTypesDefault() {
        let seats = Seat.samples(2)

        let expectedNumbers = [1, 2]
        let expectedRows = ["Seat 1", "Seat 2"]
        #expect(Seat.sample().number == 0)
        #expect(seats.map(\.number) == expectedNumbers)
        #expect(seats.map(\.row) == expectedRows)
    }

    @Test("Marks written in backticks or with the module's name are read")
    func marksInBackticksOrWithTheModuleNameAreRead() {
        let fee = Fee.sample()
        let tax = Tax.sample(percent: 14)

        #expect(fee.currency == "EGP")
        #expect(fee.source == "marked")
        #expect(tax.percent == 14)
    }

    @Test("A SampleDefault on a property no init sets is left alone")
    func markOnAPropertyNoInitSetsIsLeftAlone() {
        // `var` because reading a lazy property is a mutating access.
        var rack = Rack.sample()

        let expectedCache: [Int] = []
        #expect(rack.kind == "wall")
        #expect(Rack.limit == 1)
        #expect(rack.cache == expectedCache)
        #expect(rack.doubled == 6)
        #expect(rack.width == 1)
        #expect(rack.depth == 1)
    }

    @Test("A SampleDefault on a property with no written type sets the init's parameter of its name")
    func markOnAPropertyWithNoWrittenTypeIsRead() {
        #expect(Rack.sample().rows == 3)
    }

    @Test("A SampleDefault on a lazy property sets the init parameter that matches it")
    func sampleDefaultOnALazyPropertyReachesItsParameter() {
        // `var` because reading a lazy property is a mutating access.
        var turnstile = Turnstile.sample()

        #expect(turnstile.count == 9)
    }

    @Test("A SampleDefault on a declaration of two properties sets the parameter of each")
    func sampleDefaultOnTwoPropertiesReachesBothParameters() {
        let grid = Grid.sample(rows: 2)

        #expect(grid.columns == 4)
        #expect(grid.rows == 2)
    }

    @Test("A SampleDefault sets the parameter the init reads by name, not one it ignores")
    func markSkipsAnIgnoredParameter() {
        let meter = Meter.sample()

        #expect(meter.count == 7)
    }

    @Test("A SampleDefault sets only the parameter the init reads by the property's name")
    func sampleDefaultSetsOnlyTheParameterReadByItsName() {
        let tallies = Tally.samples(2)

        let expectedTotals = [1, 2]
        #expect(Tally.sample().count == 7)
        #expect(Tally.sample().total == 0)
        #expect(tallies.map(\.total) == expectedTotals)
    }

    @Test("An init on the main actor gives a sample and samples a main actor test calls directly")
    @MainActor
    func mainActorInitGivesAMainActorSample() {
        let greeting = Greeting.sample(text: "Hello")
        let greetings = Greeting.samples(2)
        let notice = Notice.sample(text: "Closed")

        let expectedTexts = ["Greeting 1", "Greeting 2"]
        #expect(greeting.text == "Hello")
        #expect(greetings.map(\.text) == expectedTexts)
        #expect(notice.text == "Closed")
    }

    @Test("An init inside #if beside the one written outside it leaves the sample to that one")
    func initInsideIfLeavesTheSampleToTheOtherOne() {
        let ticket = Pass.sample(owner: "Ana")

        #expect(ticket.holder == "Ana")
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

/// A struct whose `init` takes a value it ignores, which the sample still passes by its label.
@Sample
struct Badge {
    let title: String

    init(rating _: Int, title: String) {
        self.title = title
    }
}

/// A struct whose `init` takes its values with `consuming` and `borrowing`.
@Sample
struct Seat {
    let number: Int
    let row: String

    init(number: consuming Int, row: borrowing String) {
        self.number = number
        self.row = copy row
    }
}

/// A struct whose marks are written in backticks, with two `init`s that record which one built it.
@Sample
struct Fee {
    @`SampleDefault`("EGP") let currency: String
    let source: String

    init(amount _: Decimal) {
        currency = "USD"
        source = "amount"
    }

    @`SampleInit`

    init(currency: String) {
        self.currency = currency
        source = "marked"
    }
}

/// A struct whose `init` mark is written with the module's name.
@Sample
struct Tax {
    let percent: Int

    init(rate: Double) {
        percent = Int(rate * 100)
    }

    @UnderstudySamples.SampleInit

    init(percent: Int) {
        self.percent = percent
    }
}

/// A struct with `@SampleDefault` marks on properties its `init` doesn't set (static, a `let` with
/// its value, lazy and computed), which are left alone, on a property with no written type, which
/// its `init` sets, and a pair of properties declared together that its `init` sets without a
/// parameter.
@Sample
struct Rack {
    @SampleDefault(9) static let limit = 1
    /// The cache a rack's mark names, which the sample never sets because no `init` takes it.
    static let fullCache = [1]
    // Default because `@SampleDefault` replaces a declared default in the sample.
    @SampleDefault("floor") let kind = "wall"
    // `var` because a rack can gain rows; its type is left unwritten on purpose.
    // Default because `@SampleDefault` replaces a declared default in the sample.
    @SampleDefault(3) var rows = 1
    // `var` because a lazy property no init sets is the shape under test, so no_lazy_var is off.
    // swiftlint:disable:next no_lazy_var
    @SampleDefault(Rack.fullCache) lazy var cache: [Int] = []
    let (width, depth): (Int, Int)

    @SampleDefault(2) var doubled: Int {
        rows * 2
    }

    init(rows: Int) {
        self.rows = rows
        (width, depth) = (1, 1)
    }
}

/// A struct with an `init` outside `#if`, which its sample calls, and another inside it.
@Sample
struct Pass {
    let holder: String

    init(owner: String) {
        holder = owner
    }

    #if DEBUG
        init(debugHolder: String) {
            holder = debugHolder
        }
    #endif
}

/// A struct whose `init` is isolated to the main actor, while the struct isn't.
@Sample
struct Greeting {
    let text: String

    @MainActor
    init(text: String) {
        self.text = text
    }
}

/// A struct whose `init` sets a lazy property that has a `@SampleDefault`.
@Sample
struct Turnstile {
    // `var` because a lazy property is the shape under test, so the no_lazy_var rule is off here.
    // swiftlint:disable:next no_lazy_var
    @SampleDefault(9) lazy var count: Int = 1

    init(count: Int) {
        self.count = count
    }
}

/// A struct whose one `@SampleDefault` mark is on a declaration of two properties.
@Sample
struct Grid {
    // `var` because one declaration of two properties is the shape under test.
    @SampleDefault(4) var columns, rows: Int

    init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
    }
}

/// A struct whose `init` is isolated to the main actor, written with the actor's module name.
@Sample
struct Notice {
    let text: String

    @_Concurrency.MainActor

    init(text: String) {
        self.text = text
    }
}

/// A struct whose property name is one `init` parameter's label and another's inner name, so its
/// `@SampleDefault` sets only the parameter the `init` reads by that name.
@Sample
struct Tally {
    @SampleDefault(7) let count: Int
    let total: Int

    init(count total: Int, amount count: Int) {
        self.total = total
        self.count = count
    }
}

/// A struct whose `init` ignores the parameter labeled like its marked property and reads the
/// property's value from another one.
@Sample
struct Meter {
    @SampleDefault(7) let count: Int

    init(count _: Int, amount count: Int) {
        self.count = count
    }
}

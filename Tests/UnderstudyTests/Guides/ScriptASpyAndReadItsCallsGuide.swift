//
//  ScriptASpyAndReadItsCallsGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Script a spy and read its calls" article, as the article shows them.
@Suite("Guide: script a spy and read its calls")
struct ScriptASpyAndReadItsCallsGuide {
    @Test("A spy keeps every call, in order")
    func spyKeepsEveryCall() {
        let catalog = SpyCatalog()

        _ = catalog.product(id: 7)
        _ = catalog.product(id: 9)

        let expectedIDs = [7, 9]
        #expect(catalog.productSpy.calls == expectedIDs)
        #expect(catalog.productSpy.callCount == 2)
        #expect(catalog.productSpy.lastCall == 9)
        #expect(catalog.productSpy.wasCalled)
    }

    @Test("A function with several parameters records them as a labelled tuple")
    func severalParametersAreALabelledTuple() {
        let finder = SpyFinder()

        _ = finder.search(for: "lamp", limit: 5)

        #expect(finder.searchSpy.lastCall?.query == "lamp")
        #expect(finder.searchSpy.lastCall?.limit == 5)
    }

    @Test("A double answers what it was made with, then what the test scripts")
    func doubleAnswersWhatTheTestScripts() throws {
        // price answers 0
        let pricing = SpyPricing(product: .apple)
        // price answers 10
        let pricier = SpyPricing(price: 10, product: .apple)
        #expect(pricing.price(forProduct: 1) == 0)
        #expect(pricier.price(forProduct: 1) == 10)
        let loader = SpyLoader()

        // every later call
        pricing.priceSpy.willReturn(12)
        // the next two calls, then back to 12
        pricing.priceSpy.willReturnNext(1, then: 2)
        // worked out from the input
        pricing.priceSpy.willAnswer { productID in
            productID * 100
        }

        // a function that throws
        loader.loadSpy.willThrow(LoadError.offline)
        loader.loadSpy.willGiveNext(
            .failure(LoadError.offline),
            then: .success("ok")
        )

        #expect(pricing.price(forProduct: 3) == 300)
        #expect(throws: LoadError.offline) { try loader.load() }
        #expect(try loader.load() == "ok")
        #expect(throws: LoadError.offline) { try loader.load() }
    }

    @Test("An answer awaits a value the test keeps on an actor")
    func answerAwaitsAValue() async {
        let names = [7: "Ana"]
        let accounts = Accounts(names: names)
        let profile = SpyProfile()
        let welcome = WelcomeScreen(profile: profile)

        profile.nameSpy.willAnswer { [accounts] userID in
            await accounts.name(of: userID)
        }

        let greeting = await welcome.greeting(for: 7)

        #expect(greeting == "Hello, Ana")
    }

    @Test("An answer changes an inout argument, and the spy keeps it as it was before the call")
    func answerChangesAnInoutArgument() {
        let normalizer = SpyNormalizer()
        let draft = Draft(normalizer: normalizer)

        normalizer.normalizeSpy.willAnswerChanging { text in
            text = text.lowercased()
        }

        let title = draft.save(title: "Hello")

        let expectedTitles = ["Hello"]
        #expect(title == "hello")
        #expect(normalizer.normalizeSpy.calls == expectedTitles)

        normalizer.trimSpy.willAnswerChanging { input in
            input.text = String(input.text.prefix(input.length))
            return true
        }

        #expect(draft.preview(title: "Hello") == "Hel…")
    }

    @Test("A spy evaluates an autoclosure once and records its value")
    func autoclosureValueIsRecorded() {
        let log = SpyLog()
        let importer = FileImporter(log: log)

        importer.importFile(named: "prices.csv")

        let expectedMessages = ["Importing prices.csv"]
        #expect(log.debugSpy.calls == expectedMessages)
    }

    @Test("A function with typed throws throws the error the test scripts, as its type")
    func typedThrowsThrowsTheScriptedError() async {
        let auth = SpyAuth(signIn: Account(email: "ana@example.com"))

        // the caller catches an AuthError
        auth.signInSpy.willThrow(AuthError.wrongPassword)

        do {
            _ = try await auth.signIn(email: "ana@example.com", password: "secret")
            Issue.record("The sign in should have thrown")
        } catch {
            #expect(error == .wrongPassword)
        }
    }

    @Test("Reset forgets the calls so far, so the test checks one step at a time")
    func resetChecksOneStepAtATime() {
        let analytics = SpyAnalytics()
        let checkout = TrackedCheckout(analytics: analytics)

        checkout.addItem(.apple)
        analytics.trackSpy.reset()

        checkout.complete()

        let expectedEvents = ["checkout"]
        #expect(analytics.trackSpy.calls == expectedEvents)
    }
}

/// Where the app reads who a user is.
private protocol Profile {
    func name(of userID: Int) async -> String
}

/// The profile the awaiting answer scripts.
///
/// - `Profile`: stands in for the one that asks a server.
@GenerateSpies
private final class SpyProfile: Profile {
    @Spied func name(of userID: Int) async -> String
}

/// The names the test keeps, on an actor of its own.
private actor Accounts {
    /// Each user's name.
    private let names: [Int: String]

    /// Creates the accounts with these names.
    init(names: [Int: String]) {
        self.names = names
    }

    /// The name of the user with `userID`, or `stranger`.
    func name(of userID: Int) -> String {
        names[userID] ?? "stranger"
    }
}

/// The code under test: greets a user by name.
private struct WelcomeScreen {
    /// Where it reads the name.
    let profile: any Profile

    /// What it shows the user with `userID`.
    func greeting(for userID: Int) async -> String {
        "Hello, \(await profile.name(of: userID))"
    }
}

/// Cleans up a draft's text in place.
private protocol Normalizer {
    /// Rewrites `text` in its normal form.
    func normalize(_ text: inout String)
    /// Cuts `text` to `length` characters, and says whether it cut anything.
    func trim(_ text: inout String, to length: Int) -> Bool
}

/// The normalizer the examples script.
///
/// - `Normalizer`: stands in for the one that rewrites text.
@GenerateSpies
private final class SpyNormalizer: Normalizer {
    @Spied func normalize(_ text: inout String)
    @Spied func trim(_ text: inout String, to length: Int) -> Bool
}

/// The code under test: a draft whose title is normalized before it is saved.
private struct Draft {
    /// What normalizes the title.
    let normalizer: any Normalizer

    /// The title it saves for `title`.
    func save(title: String) -> String {
        // `var` because the normalizer rewrites it.
        var saved = title
        normalizer.normalize(&saved)
        return saved
    }

    /// The start of `title`, with `…` when it was cut.
    func preview(title: String) -> String {
        // `var` because the normalizer cuts it.
        var preview = title
        let wasCut = normalizer.trim(&preview, to: 3)
        return wasCut ? preview + "…" : preview
    }
}

/// Where the app writes what it does.
private protocol Log {
    /// Writes `message` when the log level asks for it.
    func debug(_ message: @autoclosure () -> String)
}

/// The log the examples read.
///
/// - `Log`: stands in for the one that writes to a file.
@GenerateSpies
private final class SpyLog: Log {
    @Spied func debug(_ message: @autoclosure () -> String)
}

/// The code under test: imports files and logs each one.
private struct FileImporter {
    /// Where it logs each file.
    let log: any Log

    /// Imports the file `name`.
    func importFile(named name: String) {
        log.debug("Importing \(name)")
    }
}

/// A product in the shop.
///
/// Conformances:
/// - `Equatable`, so a test can compare the product a double answers.
/// - `Sendable`, so a spy can keep it as an answer.
private struct Product: Equatable, Sendable {
    /// An apple, the product the examples answer with.
    static let apple = Self(name: "Apple")

    /// The product's name.
    let name: String
}

/// Where the app looks products up.
private protocol Catalog {
    func product(id productID: Int) -> Product?
}

/// The catalog the examples read.
///
/// Conformances:
/// - `Catalog`, so it stands in for the real catalog.
@GenerateSpies
private final class SpyCatalog: Catalog {
    @Spied func product(id productID: Int) -> Product?
}

/// What searches the shop.
private protocol ProductFinder {
    func search(for query: String, limit: Int) -> [Product]
}

/// The finder the labelled tuple example reads.
///
/// Conformances:
/// - `ProductFinder`, so it stands in for the real finder.
@GenerateSpies
private final class SpyFinder: ProductFinder {
    @Spied func search(for query: String, limit: Int) -> [Product]
}

/// What prices products.
private protocol Pricing {
    func price(forProduct productID: Int) -> Int
    func product(id productID: Int) -> Product
}

/// The pricing the answer examples script.
///
/// Conformances:
/// - `Pricing`, so it stands in for the real pricing.
@GenerateSpies
private final class SpyPricing: Pricing {
    @Spied func price(forProduct productID: Int) -> Int
    @Spied func product(id productID: Int) -> Product
}

/// Why a load fails.
///
/// Conformances:
/// - `Error`, so a spy can throw it.
/// - `Equatable`, so a test can check which error came out.
private enum LoadError: Error, Equatable {
    case offline
}

/// What loads a page of text.
private protocol Loader {
    func load() throws -> String
}

/// The loader the throwing examples script.
///
/// Conformances:
/// - `Loader`, so it stands in for the real loader.
@GenerateSpies
private final class SpyLoader: Loader {
    @Spied func load() throws -> String
}

/// A signed in account.
///
/// Conformances:
/// - `Sendable`, so a spy can keep it as an answer.
private struct Account: Sendable {
    /// The account's email address.
    let email: String
}

/// Why signing in fails.
///
/// Conformances:
/// - `Error`, so a spy can throw it.
private enum AuthError: Error {
    case wrongPassword
}

/// What signs a user in, throwing only an `AuthError`.
private protocol AuthService {
    func signIn(email: String, password: String) async throws(AuthError) -> Account
}

/// The sign in the typed throws example scripts.
///
/// Conformances:
/// - `AuthService`, so it stands in for the real sign in.
@GenerateSpies
private final class SpyAuth: AuthService {
    @Spied func signIn(
        email: String,
        password: String
    ) async throws(AuthError) -> Account
}

/// What records the events of the shop.
private protocol Analytics {
    func track(_ event: String)
}

/// The analytics the reset example reads.
///
/// Conformances:
/// - `Analytics`, so it stands in for the real analytics.
@GenerateSpies
private final class SpyAnalytics: Analytics {
    @Spied func track(_ event: String)
}

/// A checkout that records an event for each step.
private struct TrackedCheckout {
    let analytics: any Analytics

    func addItem(_ product: Product) {
        analytics.track("add \(product.name)")
    }

    func complete() {
        analytics.track("checkout")
    }
}

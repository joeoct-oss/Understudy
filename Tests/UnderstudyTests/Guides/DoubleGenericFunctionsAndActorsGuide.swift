//
//  DoubleGenericFunctionsAndActorsGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// The examples of the "Double generic functions and actors" article, as the article shows them.
@Suite("Guide: double generic functions and actors")
struct DoubleGenericFunctionsAndActorsGuide {
    @Test("A generic function's answer comes back as the type the caller asks for")
    func genericAnswerComesBackAsTheCallersType() {
        let cache = SpyCache()

        cache.valueSpy.willReturn(42)
        // 42
        let count: Int? = cache.value(for: "count")

        #expect(count == 42)
    }

    @Test("A generic parameter inside an array is recorded in an array")
    func genericArrayIsRecordedInAnArray() {
        let tagger = SpyTagger()

        let newLabels = [Label.new]
        tagger.tagsSpy.willReturn(newLabels)
        let labels: [Label] = tagger.tags(newLabels)

        #expect(labels == newLabels)
        #expect(tagger.tagsSpy.lastCall?.first as? Label == .new)
    }

    @Test("A Result of a generic parameter comes back as the caller's type, with its value or its error")
    func genericResultComesBackAsTheCallersType() {
        let archive = ArchiveSpy(open: .success(42))
        let count: Result<Int, ArchiveError> = archive.open("count")
        #expect(count == .success(42))

        archive.openSpy.willReturn(.failure(.locked))
        let name: Result<String, ArchiveError> = archive.open("name")
        #expect(name == .failure(.locked))
    }

    @Test("A tuple with a generic parameter in it is recorded part by part")
    func genericTupleIsRecordedPartByPart() {
        let leaderboard = LeaderboardSpy()

        leaderboard.rank((item: "Ada", score: 7))
        #expect(leaderboard.rankSpy.lastCall?.item as? String == "Ada")
        #expect(leaderboard.rankSpy.lastCall?.score == 7)
    }

    @Test("A test finishes a call through its recorded completion handler")
    func recordedCompletionHandlerFinishesTheCall() throws {
        let loader = LoaderSpy()
        let screen = ProfileScreen(loader: loader)

        screen.appear()
        let call = try #require(loader.loadSpy.lastCall)
        call.completion(.success(Profile(name: "Ada")))
        #expect(screen.title == "Ada")
    }

    // A protocol requirement that throws its generic parameter needs Swift 6.2 or later.
    #if compiler(>=6.2)
        @Test("A function that throws a generic error type throws the scripted error as the caller's type")
        func genericErrorTypeIsThrownAsTheCallersType() {
            let keychain = KeychainSpy(secret: "hunter2")

            keychain.secretSpy.willThrow(KeychainError.locked)
            #expect(throws: KeychainError.locked) {
                try keychain.secret(for: "ana", as: KeychainError.self)
            }

            #expect(keychain.secretSpy.lastCall?.account == "ana")
        }
    #endif

    @Test("A rethrows function's spy records and answers, and never calls the closure")
    func rethrowsSpyRecordsAndAnswers() {
        let database = DatabaseSpy()

        database.transactionSpy.willReturn(2)
        let changes = database.transaction(named: "import") { }
        #expect(changes == 2)
        #expect(database.transactionSpy.lastCall == "import")
    }

    @Test("A hand-written rethrows function runs the closure and still records the call")
    func handWrittenRethrowsRunsTheClosure() {
        let database = RunningDatabase()
        // `var` because the closure counts each run.
        var runs = 0

        _ = database.transaction(named: "import") { runs += 1 }

        #expect(runs == 1)
        #expect(database.transactionSpy.lastCall == "import")
    }

    @Test("A hand-written rethrows function records the call even when the closure throws")
    func handWrittenRethrowsRecordsAThrowingRun() {
        let database = RunningDatabase()

        #expect(throws: ImportFailure.self) {
            try database.transaction(named: "import") { throw ImportFailure() }
        }

        #expect(database.transactionSpy.lastCall == "import")
    }

    @Test("An actor double's spies are read without await")
    func actorSpiesAreReadWithoutAwait() async throws {
        let store = SpyStore()

        try await store.save(.apple)
        #expect(store.saveSpy.callCount == 1)
    }
}

/// What keeps decoded values by key.
private protocol Cache {
    func value<Value: Decodable>(for key: String) -> Value?
}

/// The cache the generic example scripts.
///
/// Conformances:
/// - `Cache`, so it stands in for the real cache.
@GenerateSpies
private final class SpyCache: Cache {
    @Spied func value<Value: Decodable>(
        for key: String
    ) -> Value?
}

/// Something a tagger can tag.
///
/// Requirements:
/// - `Sendable`, so a spy can keep it.
private protocol Tag: Sendable { }

/// A label shown on a product.
///
/// Conformances:
/// - `Tag`, so a tagger can tag it.
/// - `Equatable`, so a test can compare labels.
private enum Label: Tag, Equatable {
    case new
}

/// What tags items.
private protocol Tagger {
    func tags<Tagged: Tag>(_ items: [Tagged]) -> [Tagged]
}

/// The tagger the array example scripts.
///
/// Conformances:
/// - `Tagger`, so it stands in for the real tagger.
@GenerateSpies
private final class SpyTagger: Tagger {
    // tagsSpy records [any Tag]
    @Spied func tags<Tagged: Tag>(
        _ items: [Tagged]
    ) -> [Tagged]
}

/// Why an archive couldn't open what it keeps.
///
/// Conformances:
/// - `Error`, so a `Result` can hold it.
private enum ArchiveError: Error {
    case locked
}

/// Opens values of any type by key.
@GenerateSpies
private protocol Archive {
    // openSpy answers Result<any Decodable, ArchiveError>
    func open<Value: Decodable>(
        _ key: String
    ) -> Result<Value, ArchiveError>
}

/// Ranks items of any type by their scores.
///
/// Constraints:
/// - `rank` needs `Hashable`, because a leaderboard keeps each item once.
@GenerateSpies
private protocol Leaderboard {
    // rankSpy records (item: any Hashable, score: Int)
    func rank<Item: Hashable>(
        _ entry: (item: Item, score: Int)
    )
}

/// Whose profile the completion handler example shows.
///
/// Conformances:
/// - `Decodable`, so a loader can read it.
/// - `Sendable`, so a completion handler can carry it.
private struct Profile: Decodable, Sendable {
    let name: String
}

/// Loads values of any type and hands them to a completion handler.
@GenerateSpies
private protocol Loader {
    func load<Value: Decodable & Sendable>(
        _ key: String,
        completion: @escaping @Sendable (Result<Value, any Error>) -> Void
    )
}

/// A screen that shows a profile's name once it is loaded.
///
/// Conformances:
/// - `@unchecked Sendable`, so its loader's handler can hold it: `lock` guards `loadedTitle`.
private final class ProfileScreen: @unchecked Sendable {
    private let loader: any Loader
    private let lock: NSLock
    // `var` because the title changes when the profile arrives.
    private var loadedTitle: String

    var title: String {
        lock.withLock { loadedTitle }
    }

    init(loader: any Loader) {
        self.loader = loader
        self.lock = NSLock()
        self.loadedTitle = ""
    }

    func appear() {
        loader.load("profile") { [self] (result: Result<Profile, any Error>) in
            lock.withLock { loadedTitle = (try? result.get().name) ?? "" }
        }
    }
}

// A protocol requirement that throws its generic parameter needs Swift 6.2 or later.
#if compiler(>=6.2)
    /// Why a keychain couldn't give a secret.
    ///
    /// Conformances:
    /// - `Error`, so a keychain can throw it as the caller's error type.
    /// - `Equatable`, so a test can check which error came out.
    private enum KeychainError: Error, Equatable {
        case locked
    }

    /// Gives secrets by account, throwing whichever error type the caller asks for.
    @GenerateSpies
    private protocol Keychain {
        func secret<Failure: Error>(
            for account: String,
            as failure: Failure.Type
        ) throws(Failure) -> String
    }
#endif

/// Runs work in a named transaction, throwing only what that work throws.
@GenerateSpies
private protocol Database {
    func transaction(
        named name: String,
        _ work: () throws -> Void
    ) rethrows -> Int
}

/// Why an import stopped, which a transaction's work throws.
///
/// Conformances:
/// - `Error`, so the work can throw it.
private struct ImportFailure: Error { }

/// A database whose transactions run the work they are given, written by hand.
///
/// Conformances:
/// - `Database`, so it stands in for the real database.
private final class RunningDatabase: Database {
    let transactionSpy: Spy<String, Int>

    init() {
        transactionSpy = Spy<String, Int>(returning: 0)
    }

    func transaction(
        named name: String,
        _ work: () throws -> Void
    ) rethrows -> Int {
        let answer = transactionSpy(name)
        try work()
        return answer
    }
}

/// An item a store saves.
///
/// Conformances:
/// - `Sendable`, so it can cross into the store's actor.
private enum Item: Sendable {
    case apple
}

/// Saves items on its own actor.
///
/// Requirements:
/// - `Actor`, so saves run one at a time and the double must be an actor too.
private protocol Store: Actor {
    func save(_ item: Item) async throws
}

/// The store the actor example checks.
///
/// Conformances:
/// - `Store`, so it stands in for the real store.
@GenerateSpies
private actor SpyStore: Store {
    @Spied func save(_ item: Item) async throws
}

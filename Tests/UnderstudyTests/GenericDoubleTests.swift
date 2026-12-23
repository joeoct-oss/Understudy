//
//  GenericDoubleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double of a generic function behaves once the compiler builds it.
@Suite("Generated doubles of generic functions")
struct GenericDoubleTests {
    @Test("Generic methods record their inputs and answer with the type the caller asks for")
    func genericMethodsRecordTheirInputsAndAnswerAsTheCallerAsks() async throws {
        let cache = SpyCache(load: 7)
        cache.valueSpy.willReturn("cached")

        cache.store(42, for: "answer")
        let text: String? = cache.value(for: "name")
        let missing: Int? = cache.missing(for: "none")
        let number: Int = try await cache.load("count")

        #expect(cache.storeSpy.lastCall?.value as? Int == 42)
        #expect(cache.storeSpy.lastCall?.key == "answer")
        #expect(text == "cached")
        #expect(missing == nil)
        #expect(number == 7)
    }

    @Test("A generic parameter named like an attribute leaves the attribute alone")
    func genericNamedLikeAnAttributeLeavesTheAttribute() {
        let protocolQueue = QueueSpy()
        let classQueue = SpyQueue()

        protocolQueue.keep("report") { }
        classQueue.keep(3) { }

        #expect(protocolQueue.keepSpy.lastCall?.value as? String == "report")
        #expect(classQueue.keepSpy.lastCall?.value as? Int == 3)
        #expect(protocolQueue.keepSpy.callCount == 1)
        #expect(classQueue.keepSpy.callCount == 1)
    }

    @Test("A generic parameter named like an attribute's argument leaves the argument alone")
    func genericNamedLikeAnAttributeArgumentLeavesTheArgument() {
        let protocolQueue = QueueSpy()
        let classQueue = SpyQueue()

        protocolQueue.run("report") { }
        classQueue.run(3) { }

        #expect(protocolQueue.runSpy.lastCall?.value as? String == "report")
        #expect(classQueue.runSpy.lastCall?.value as? Int == 3)
    }

    @Test("A generic parameter named like the some keyword leaves an opaque parameter alone")
    func genericNamedLikeSomeLeavesAnOpaqueParameter() {
        let protocolQueue = QueueSpy()
        let classQueue = SpyQueue()

        protocolQueue.pair("left", thing: 1)
        classQueue.pair(2, thing: "right")

        #expect(protocolQueue.pairSpy.lastCall?.value as? String == "left")
        #expect(protocolQueue.pairSpy.lastCall?.thing as? Int == 1)
        #expect(classQueue.pairSpy.lastCall?.value as? Int == 2)
        #expect(classQueue.pairSpy.lastCall?.thing as? String == "right")
    }

    @Test("A protocol's returned set of a generic whose constraint names another generic is answered")
    func returnedSetOfGenericConstrainedByAnotherIsAnswered() {
        let collector = CollectorSpy()
        let numbers = [1, 2]
        let scripted: Set<AnyHashable> = [AnyHashable(numbers)]
        collector.collectSpy.willReturn(scripted)

        let expected: Set<[Int]> = [numbers]

        let collected: Set<[Int]> = collector.collect(1)

        #expect(collected == expected)
        #expect(collector.collectSpy.lastCall as? Int == 1)
    }

    @Test("A constraint whose attribute is named like a generic parameter is recorded")
    func constraintWithAttributeNamedLikeGenericIsRecorded() {
        let protocolQueue = QueueSpy()
        let classQueue = SpyQueue()
        let jobs: [@Sendable () -> Void] = [{ }, { }]

        protocolQueue.hold("report", jobs: jobs)
        classQueue.hold(3, jobs: jobs)

        #expect(protocolQueue.holdSpy.lastCall?.value as? String == "report")
        #expect(classQueue.holdSpy.lastCall?.value as? Int == 3)
        #expect((protocolQueue.holdSpy.lastCall?.jobs as? [@Sendable () -> Void])?.count == 2)
        #expect((classQueue.holdSpy.lastCall?.jobs as? [@Sendable () -> Void])?.count == 2)
    }

    @Test("A set of a generic parameter whose constraint names another generic parameter is recorded")
    func setOfGenericConstrainedByAnotherIsRecorded() {
        let protocolQueue = QueueSpy()
        let classQueue = SpyQueue()
        let numbers = [1, 2]
        let words = ["first"]
        let numberSets: Set<[Int]> = [numbers]
        let wordSets: Set<[String]> = [words]
        let recordedNumbers: Set<AnyHashable> = [AnyHashable(numbers)]
        let recordedWords: Set<AnyHashable> = [AnyHashable(words)]

        protocolQueue.gather(1, items: numberSets)
        classQueue.gather("first", items: wordSets)

        #expect(protocolQueue.gatherSpy.lastCall?.value as? Int == 1)
        #expect(protocolQueue.gatherSpy.lastCall?.items == recordedNumbers)
        #expect(classQueue.gatherSpy.lastCall?.value as? String == "first")
        #expect(classQueue.gatherSpy.lastCall?.items == recordedWords)
    }

    @Test("A generic parameter inside an array or optional is recorded")
    func genericArrayParameterIsRecorded() {
        let noItems: [Int] = []
        let noLookup: [String: Int] = [:]
        let noUnique: Set<Int> = []
        let bag = SpyBag(all: noItems, lookup: noLookup, unique: noUnique)

        let expectedNumbers = [1, 2]
        let expectedLetters = ["a"]
        bag.put(expectedNumbers, first: nil)
        bag.put(expectedLetters, first: "b")

        #expect(bag.putSpy.calls.first?.items as? [Int] == expectedNumbers)
        #expect(bag.putSpy.lastCall?.items as? [String] == expectedLetters)
        #expect(bag.putSpy.lastCall?.first as? String == "b")
    }

    @Test("A generic answer inside a collection comes back as the caller's type")
    func genericArrayAnswerComesBackTyped() {
        let expectedItems = [3]
        let expectedFound = ["a": 1]
        let expectedUnique: Set = [5]
        let expectedShelved = ["x"]
        let asked = ["b": 2]
        let askedUnique: Set = [5, 6]
        let bag = SpyBag(all: expectedItems, lookup: expectedFound, unique: expectedUnique)
        let protocolBag = ShelfSpy(all: expectedShelved)

        let items: [Int] = bag.all()
        let found: [String: Int] = bag.lookup(asked)
        let unique: Set<Int> = bag.unique(askedUnique)
        let shelved: [String] = protocolBag.all()

        #expect(items == expectedItems)
        #expect(found == expectedFound)
        #expect(unique == expectedUnique)
        #expect(shelved == expectedShelved)
        #expect(bag.lookupSpy.lastCall?["b"] as? Int == 2)
        let recordedUnique: Set<AnyHashable> = [5, 6]
        #expect(bag.uniqueSpy.lastCall == recordedUnique)
    }

    @Test("Containers inside one another are recorded and come back as the caller's type")
    func nestedContainersAreRecordedAndAnswered() {
        let noItems: [Int] = []
        let shelf = ShelfSpy(all: noItems)
        let scripted: [String: [(any Hashable)?]] = ["odd": [1, nil]]
        shelf.sortSpy.willReturn(scripted)
        let rows = [[1, nil], [3]]
        let kinds: [String: Set<Int>] = ["even": [2]]

        let sorted = shelf.sort(rows, by: kinds)

        let expected: [String: [Int?]] = ["odd": [1, nil]]
        #expect(sorted == expected)
        #expect(shelf.sortSpy.lastCall?.rows as? [[Int?]] == rows)
        let recordedKinds: [String: Set<AnyHashable>] = ["even": [2]]
        #expect(shelf.sortSpy.lastCall?.kinds == recordedKinds)
    }

    @Test("A protocol's generic method gets a spy that records and answers")
    func protocolGenericMethodGetsASpy() {
        let reader = ReaderSpy(read: 3.5)

        let value: Double = reader.read("ratio")

        let expectedKeys = ["ratio"]
        #expect(reader.readSpy.calls == expectedKeys)
        #expect(value == 3.5)
    }
}

/// Keeps values of any type under keys.
///
/// Constraints:
/// - `store` needs `Codable` and `value` needs `Decodable`, as a cache that saves to disk would.
/// - `load` needs `Sendable`, because its answer crosses from the cache's task to the caller's.
private protocol Cache {
    func store<Value: Codable>(_ value: Value, for key: String)
    func value<Value: Decodable>(for key: String) -> Value?
    func missing<Value>(for key: String) -> Value?
    func load<Value: Sendable>(_ key: String) async throws -> Value
}

/// A cache whose answers the test chose, whatever type the caller asks for.
///
/// Conformances:
/// - `Cache`, so a test can pass it where a cache is expected.
///
/// Constraints:
/// - Each method keeps the constraint `Cache` declares for it, so the spy's signatures match.
@GenerateSpies
private final class SpyCache: Cache {
    @Spied func store<Value: Codable>(_ value: Value, for key: String)
    @Spied func value<Value: Decodable>(for key: String) -> Value?
    @Spied func missing<Value>(for key: String) -> Value?
    @Spied func load<Value: Sendable>(_ key: String) async throws -> Value
}

/// Holds items of any type, in arrays, dictionaries and sets.
///
/// Constraints:
/// - `all` needs `Codable`, as a bag read from disk would.
/// - `unique` needs `Hashable`, because its items go in a `Set`.
private protocol Bag {
    func put<Item>(_ items: [Item], first: Item?)
    func all<Item: Codable>() -> [Item]
    func lookup<Item>(_ map: [String: Item]) -> [String: Item]
    func unique<Item: Hashable>(_ items: Set<Item>) -> Set<Item>
}

/// A bag whose answers the test chose, whatever item type the caller asks for.
///
/// Conformances:
/// - `Bag`, so a test can pass it where a bag is expected.
///
/// Constraints:
/// - Each method keeps the constraint `Bag` declares for it, so the spy's signatures match.
@GenerateSpies
private final class SpyBag: Bag {
    @Spied func put<Item>(_ items: [Item], first: Item?)
    @Spied func all<Item: Codable>() -> [Item]
    @Spied func lookup<Item>(_ map: [String: Item]) -> [String: Item]
    @Spied func unique<Item: Hashable>(_ items: Set<Item>) -> Set<Item>
}

/// Lists the items on a shelf, of any type.
///
/// Constraints:
/// - `all` needs `Codable`, as a shelf read from disk would.
/// - `sort` needs `Hashable`, because the items of a kind go in a `Set`.
@GenerateSpies
private protocol Shelf {
    func all<Item: Codable>() -> [Item]
    func sort<Item: Hashable>(_ rows: [[Item?]], by kinds: [String: Set<Item>]) -> [String: [Item?]]
}

/// Reads settings of any type.
///
/// Constraints:
/// - `read` needs `Decodable`, because settings are decoded from storage.
@GenerateSpies
private protocol Reader {
    func read<Value: Decodable>(_ key: String) -> Value
}

/// Collects sets of sequences of a value's type. Only a protocol's spy writes it: a class's
/// forwarder would keep `Items: Sequence<Value>` without `Value`.
@GenerateSpies
private protocol Collector {
    func collect<Value, Items: Sequence<Value> & Hashable>(_ value: Value) -> Set<Items>
}

/// Queues values with an action to run, under a generic parameter named like the `@Sendable`
/// attribute or the `@convention(swift)` argument its action carries, gathers sets of
/// sequences of values, holds jobs under a constraint whose `@Sendable` attribute shares that
/// parameter's name, and pairs a value of a generic named `` `some` `` with a `some` thing.
@GenerateSpies
private protocol Queue {
    func keep<Sendable>(_ value: Sendable, action: @escaping @Sendable () -> Void)
    // swiftlint:disable:next generic_type_name - the lowercase name is the spelling under test
    func run<swift>(_ value: swift, action: @escaping @convention(swift) () -> Void)
    func gather<Value, Items: Sequence<Value> & Hashable>(_ value: Value, items: Set<Items>)
    func hold<Sendable, Jobs: Sequence<@Sendable () -> Void>>(_ value: Sendable, jobs: Jobs)
    // swiftlint:disable:next generic_type_name - the lowercase name is the spelling under test
    func pair<`some`>(_ value: `some`, thing: some Equatable)
}

/// A queue whose calls the test reads.
///
/// Conformances:
/// - `Queue`, so a test can pass it where a queue is expected.
@GenerateSpies
private final class SpyQueue: Queue {
    @Spied func keep<Sendable>(_ value: Sendable, action: @escaping @Sendable () -> Void)
    // swiftlint:disable:next generic_type_name - the lowercase name is the spelling under test
    @Spied func run<swift>(_ value: swift, action: @escaping @convention(swift) () -> Void)
    @Spied func gather<Value, Items: Sequence<Value> & Hashable>(_ value: Value, items: Set<Items>)
    @Spied func hold<Sendable, Jobs: Sequence<@Sendable () -> Void>>(_ value: Sendable, jobs: Jobs)
    // swiftlint:disable:next generic_type_name - the lowercase name is the spelling under test
    @Spied func pair<`some`>(_ value: `some`, thing: some Equatable)
}

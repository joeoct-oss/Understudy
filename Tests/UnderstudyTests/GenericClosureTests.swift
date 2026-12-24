//
//  GenericClosureTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// Doubles of functions that take a closure over their generic parameter, such as a completion
/// handler: the spy records one a test can call, which reaches the caller's with its own type.
@Suite("Doubles of functions with a closure over a generic parameter")
struct GenericClosureTests {
    // Exit tests exist from Swift 6.2, on the platforms that can start a process. The Swift 5
    // language mode, which `swift(>=)` reads as 5, can't pass the key path below as `Sendable`.
    #if swift(>=6.2) && (os(macOS) || os(Linux))
        /// What the exit tests read of the process they start.
        private static let standardError: [any PartialKeyPath<ExitTest.Result> & Sendable] = [\.standardErrorContent]
    #endif

    @Test("A test finishes a call through its recorded completion handler, with a value or an error")
    func completionHandlerCanBeCalledFromTheTest() throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (loadSpy, double) in [(loader.loadSpy, loader as any Loader), (spyLoader.loadSpy, spyLoader)] {
            let received = Received<Result<Int, any Error>>()
            double.load("count") { result in received.add(result) }

            let call = try #require(loadSpy.lastCall)
            call.completion(.success(42))
            call.completion(.failure(LoadError.offline))

            #expect(call.key == "count")
            #expect(try received.values.first?.get() == 42)
            #expect(throws: LoadError.offline) { try received.values.last?.get() }
        }
    }

    @Test("An optional handler is recorded when it is there, and as nil when it isn't")
    func optionalHandlerIsRecorded() throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (watchSpy, double) in [(loader.watchSpy, loader as any Loader), (spyLoader.watchSpy, spyLoader)] {
            let received = Received<String>()
            let missing: ((String, Int) -> Void)? = nil

            double.watch(missing, nil)
            double.watch({ (name: String, count: Int) in received.add("\(name) \(count)") }, nil)

            #expect(watchSpy.calls.first?.onChange == nil)
            let onChange = try #require(watchSpy.lastCall?.onChange)
            onChange("Ada", 2)
            let expected = ["Ada 2"]
            #expect(received.values == expected)
        }
    }

    @Test("What a recorded closure gives reaches the test, and its answer the caller")
    func closureResultReachesTheTest() throws {
        let loader = LoaderSpy(fill: 7)
        let spyLoader = SpyLoader(fill: 7)
        for (fillSpy, double) in [(loader.fillSpy, loader as any Loader), (spyLoader.fillSpy, spyLoader)] {
            let filled = double.fill { size in size * 2 }

            #expect(filled == 7)
            #expect(fillSpy.lastCall?(4) as? Int == 8)
        }
    }

    @Test("A recorded closure keeps its effects: async, a throw, a typed throw and a global actor")
    func closureKeepsItsEffects() async throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (refreshSpy, parseSpy, showSpy, double) in [
            (loader.refreshSpy, loader.parseSpy, loader.showSpy, loader as any Loader),
            (spyLoader.refreshSpy, spyLoader.parseSpy, spyLoader.showSpy, spyLoader),
        ] {
            let received = Received<Int>()
            await double.refresh { (value: Int) in
                guard value > 0 else {
                    throw LoadError.offline
                }
                return (value, value + 1)
            }
            double.parse { (value: Int) throws(LoadError) in
                guard value > 0 else {
                    throw .offline
                }
                return [value]
            }
            double.show { (value: Int) in received.add(value) }

            let fetch = try #require(refreshSpy.lastCall)
            let fetched = try await fetch(1)
            #expect(fetched.0 as? Int == 1)
            #expect(fetched.1 == 2)
            await #expect(throws: LoadError.offline) { _ = try await fetch(0) }
            let read = try #require(parseSpy.lastCall)
            let parsed = [3]
            #expect(try read(3) as? [Int] == parsed)
            #expect(throws: LoadError.offline) { _ = try read(0) }
            await showSpy.lastCall?(5)
            let shown = [5]
            #expect(received.values == shown)
        }
    }

    @Test("Closures in an array and a dictionary, or given by an autoclosure, are recorded")
    func closuresInContainersAreRecorded() throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (chainSpy, laterSpy, double) in [
            (loader.chainSpy, loader.laterSpy, loader as any Loader),
            (spyLoader.chainSpy, spyLoader.laterSpy, spyLoader),
        ] {
            let received = Received<String>()
            let first = { (value: Int) in received.add("first \(value)") }
            let second = { (value: Int) in received.add("second \(value)") }
            let named = ["kind": { (kind: Int.Type) in received.add("\(kind)") }]
            double.chain(first, second, named: named)
            double.later(first)

            let chained = try #require(chainSpy.lastCall)
            for step in chained.steps {
                step(1)
            }
            chained.named["kind"]?(Int.self)
            laterSpy.lastCall?(2)

            let expected = ["first 1", "second 1", "Int", "first 2"]
            #expect(received.values == expected)
        }
    }

    @Test("The closures in a tuple are recorded, a @Sendable one beside one that isn't")
    func closuresInATupleAreRecorded() throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (finishSpy, double) in [(loader.finishSpy, loader as any Loader), (spyLoader.finishSpy, spyLoader)] {
            let received = Received<String>()
            double.finish(
                (
                    show: { (value: Int) in received.add("show \(value)") },
                    done: { (value: Int) in received.add("done \(value)") }
                )
            )

            let steps = try #require(finishSpy.lastCall)
            steps.show(1)
            steps.done(2)

            let expected = ["show 1", "done 2"]
            #expect(received.values == expected)
        }
    }

    @Test("A closure that takes containers gets each as its caller's type, and one in a Result is recorded")
    func closureTakesContainers() throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (gatherSpy, double) in [(loader.gatherSpy, loader as any Loader), (spyLoader.gatherSpy, spyLoader)] {
            let received = Received<String>()
            let receive = { (one: Int?, list: [Int], pair: (first: Int, named: [String: Int]), unique: Set<Int>) in
                received.add("\(one ?? 0) \(list) \(pair.first) \(pair.named) \(unique)")
            }
            double.gather(receive, later: .success { (value: Int) in received.add("later \(value)") })

            let call = try #require(gatherSpy.lastCall)
            let list: [any Hashable] = [2, 3]
            let named: [String: any Hashable] = ["five": 5]
            let unique: Set<AnyHashable> = [6]
            call.receive(1, list, (first: 4, named: named), unique)
            try call.later.get()(7)

            let expected = ["1 [2, 3] 4 [\"five\": 5] [6]", "later 7"]
            #expect(received.values == expected)
        }
    }

    @Test("A closure in parentheses is recorded as the closure and can be called")
    func closureInParenthesesIsRecorded() throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (tapSpy, double) in [(loader.tapSpy, loader as any Loader), (spyLoader.tapSpy, spyLoader)] {
            let received = Received<String>()

            double.tap({ (value: Int) in received.add("show \(value)") }, { value in received.add("done \(value)") })

            let handlers = try #require(tapSpy.lastCall)
            handlers.show(1)
            handlers.done(2)
            let expected = ["show 1", "done 2"]
            #expect(received.values == expected)
        }
    }

    @Test("A recorded handler calls the caller's even when it has the name the spy gives an argument")
    func handlerNamedLikeTheSpysArgument() throws {
        let loader = LoaderSpy(fill: 0)
        let spyLoader = SpyLoader(fill: 0)
        for (offerSpy, double) in [(loader.offerSpy, loader as any Loader), (spyLoader.offerSpy, spyLoader)] {
            let received = Received<Int>()

            double.offer { (value: Int) in received.add(value) }

            let handler = try #require(offerSpy.lastCall)
            handler(1)
            let expected = [1]
            #expect(received.values == expected)
        }
    }

    @Test("A static function's handler is recorded and can be called")
    func staticHandlerIsRecorded() async throws {
        let received = Received<Int>()
        try await LoaderSpy.withFreshSpies {
            LoaderSpy.prepare { (value: Int) in received.add(value) }
            let done = try #require(LoaderSpy.prepareSpy.lastCall)
            done(1)
        }
        try await SpyLoader.withFreshSpies {
            SpyLoader.prepare { (value: Int) in received.add(value) }
            let done = try #require(SpyLoader.prepareSpy.lastCall)
            done(2)
        }

        let expected = [1, 2]
        #expect(received.values == expected)
    }

    @Test("An actor's completion handler is recorded and can be called")
    func actorHandlerIsRecorded() async {
        let vault = SpyVault()
        let received = Received<String>()

        await vault.open { (value: String) in received.add(value) }
        vault.openSpy.lastCall?("gold")

        let expected = ["gold"]
        #expect(received.values == expected)
    }

    #if swift(>=6.2) && (os(macOS) || os(Linux))
        @Test("A recorded handler called with another type stops the test, naming the spy and both types")
        func completionHandlerWithWrongTypeStopsTheTest() async throws {
            let result = await #expect(processExitsWith: .failure, observing: Self.standardError) {
                let loader = LoaderSpy(fill: 0)
                loader.load("count") { (_: Result<Int, any Error>) in }
                loader.loadSpy.lastCall?.completion(.success("forty-two"))
            }

            let output = String(bytes: try #require(result).standardErrorContent, encoding: .utf8) ?? ""
            #expect(output.contains("@GenerateSpies: 'completion' from loadSpy was called with String, not Int"))
        }

        @Test("A class's recorded handler called with another type stops the test too")
        func classHandlerWithWrongTypeStopsTheTest() async throws {
            let result = await #expect(processExitsWith: .failure, observing: Self.standardError) {
                let loader = SpyLoader(fill: 0)
                loader.watch({ (_: Int, _: Int) in }, nil)
                loader.watchSpy.lastCall?.onChange?("one", 1)
            }

            let output = String(bytes: try #require(result).standardErrorContent, encoding: .utf8) ?? ""
            #expect(output.contains("@GenerateSpies: 'onChange' from watchSpy was called with String, not Int"))
        }
    #endif
}

private enum LoadError: Error {
    case offline
}

/// What a caller's closures received, in order. `@unchecked Sendable`: `lock` guards `added`.
private final class Received<Value>: @unchecked Sendable {
    private let lock: NSLock
    // `var` because each call adds to it.
    private var added: [Value]

    var values: [Value] {
        lock.withLock { added }
    }

    init() {
        self.lock = NSLock()
        self.added = []
    }

    func add(_ value: Value) {
        lock.withLock { added.append(value) }
    }
}

@GenerateSpies
private protocol Loader {
    static func prepare<Value: Sendable>(_ done: @escaping @Sendable (Value) -> Void)
    func load<Value: Decodable & Sendable>(
        _ key: String,
        completion: @escaping @Sendable (Result<Value, any Error>) -> Void
    )
    func watch<Value>(_ onChange: ((Value, _ count: Int) -> Void)?, _ onEnd: (() -> Void)?)
    func fill<Value>(_ make: @escaping (_ size: Int) -> Value) -> Value
    func refresh<Value: Sendable>(
        _ fetch: @escaping @Sendable (Value) async throws -> (Value, Int)
    ) async
    func parse<Value>(_ read: @escaping (Value) throws(LoadError) -> [Value]?)
    func show<Value: Sendable>(_ render: @escaping @MainActor @Sendable (Value) -> Void)
    func chain<Value>(_ steps: (Value) -> Void..., named: [String: (Value.Type) -> Void])
    func later<Value>(_ handler: @autoclosure () -> (Value) -> Void)
    func tap<Value>(_ show: @escaping ((Value) -> Void), _ done: @escaping (_: (Value) -> Void))
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the name of the generated argument is under test
    func offer<Value>(_ __understudy_argument0: @escaping (Value) -> Void)
    func gather<Value: Hashable>(
        _ receive: @escaping (Value?, [Value], (first: Value, named: [String: Value]), Set<Value>) -> Void,
        later: Result<(Value) -> Void, any Error>
    )
    func finish<Value: Sendable>(_ steps: (show: (Value) -> Void, done: @Sendable (Value) -> Void))
}

@GenerateSpies
private final class SpyLoader: Loader {
    @Spied static func prepare<Value: Sendable>(_ done: @escaping @Sendable (Value) -> Void)
    @Spied func load<Value: Decodable & Sendable>(
        _ key: String,
        completion: @escaping @Sendable (Result<Value, any Error>) -> Void
    )
    @Spied func watch<Value>(_ onChange: ((Value, _ count: Int) -> Void)?, _ onEnd: (() -> Void)?)
    @Spied func fill<Value>(_ make: @escaping (_ size: Int) -> Value) -> Value
    @Spied func refresh<Value: Sendable>(
        _ fetch: @escaping @Sendable (Value) async throws -> (Value, Int)
    ) async
    @Spied func parse<Value>(_ read: @escaping (Value) throws(LoadError) -> [Value]?)
    @Spied func show<Value: Sendable>(_ render: @escaping @MainActor @Sendable (Value) -> Void)
    @Spied func chain<Value>(_ steps: (Value) -> Void..., named: [String: (Value.Type) -> Void])
    @Spied func later<Value>(_ handler: @autoclosure () -> (Value) -> Void)
    @Spied func tap<Value>(_ show: @escaping ((Value) -> Void), _ done: @escaping (_: (Value) -> Void))
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the name of the generated argument is under test
    @Spied func offer<Value>(_ __understudy_argument0: @escaping (Value) -> Void)
    @Spied func gather<Value: Hashable>(
        _ receive: @escaping (Value?, [Value], (first: Value, named: [String: Value]), Set<Value>) -> Void,
        later: Result<(Value) -> Void, any Error>
    )
    @Spied func finish<Value: Sendable>(_ steps: (show: (Value) -> Void, done: @Sendable (Value) -> Void))
}

@GenerateSpies
private actor SpyVault {
    @Spied func open<Value: Sendable>(completion: @escaping @Sendable (Value) -> Void)
}

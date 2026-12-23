//
//  GenericResultTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// Doubles of functions that take or return a `Result` of their generic parameter: the spy records
/// it as a `Result` of `any` of the constraint, and the caller gets back one of its own type.
@Suite("Doubles of functions with a Result of a generic parameter")
struct GenericResultTests {
    // Exit tests exist from Swift 6.2, on the platforms that can start a process. The Swift 5
    // language mode, which `swift(>=)` reads as 5, can't pass the key path below as `Sendable`.
    #if swift(>=6.2) && (os(macOS) || os(Linux))
        /// What the exit tests read of the process they start.
        private static let standardError: [any PartialKeyPath<ExitTest.Result> & Sendable] = [\.standardErrorContent]
    #endif

    @Test("A Result argument is recorded with its value or its error")
    func resultParameterIsRecorded() throws {
        let loader = makeLoaderSpy()
        let spyLoader = makeSpyLoader()
        for (finishSpy, double) in [
            (loader.finishSpy, loader as any Loader), (spyLoader.finishSpy, spyLoader),
        ] {
            let loaded: Result<Int, any Error> = .success(7)
            let failed: Result<String, any Error> = .failure(LoadError.offline)

            double.finish(loaded, for: "count")
            double.finish(failed, for: "name")

            #expect(try finishSpy.calls.first?.result.get() as? Int == 7)
            #expect(finishSpy.calls.first?.key == "count")
            #expect(throws: LoadError.offline) { try finishSpy.lastCall?.result.get() }
        }
    }

    @Test("A scripted Result comes back as the caller's type, with its value or its error")
    func resultReturnIsCastBack() async throws {
        let loader = makeLoaderSpy()
        let spyLoader = makeSpyLoader()
        for (loadSpy, cachedSpy, double) in [
            (loader.loadSpy, loader.cachedSpy, loader as any Loader),
            (spyLoader.loadSpy, spyLoader.cachedSpy, spyLoader),
        ] {
            let count: Result<Int, LoadError> = double.load("count")
            let missing: Result<Int, LoadError>? = double.cached("count")
            loadSpy.willReturn(.failure(.offline))
            cachedSpy.willReturn(.success("Ada"))
            let failed: Result<Int, LoadError> = double.load("count")
            let name: Result<String, LoadError>? = double.cached("name")
            let fetched: Result<Double, LoadError> = try await double.fetch("ratio")

            #expect(count == .success(1))
            #expect(missing == nil)
            #expect(failed == .failure(.offline))
            #expect(name == .success("Ada"))
            #expect(fetched == .success(2.5))
        }
    }

    @Test("A Result an autoclosure gives is evaluated once and recorded")
    func autoclosureResultIsRecorded() throws {
        let loader = makeLoaderSpy()
        let spyLoader = makeSpyLoader()
        for (noteSpy, double) in [(loader.noteSpy, loader as any Loader), (spyLoader.noteSpy, spyLoader)] {
            // `var` because the closure below counts each time it runs.
            var evaluations = 0

            func result() -> Result<Int, LoadError> {
                evaluations += 1
                return .success(evaluations)
            }

            double.note(result())

            #expect(evaluations == 1)
            #expect(try noteSpy.lastCall?.get() as? Int == 1)
        }
    }

    @Test("A Result inside a container, or holding one, is recorded and answered as the caller's type")
    func resultsInContainersAreRecordedAndAnswered() throws {
        let loader = makeLoaderSpy()
        let spyLoader = makeSpyLoader()
        for (collectSpy, double) in [
            (loader.collectSpy, loader as any Loader), (spyLoader.collectSpy, spyLoader),
        ] {
            let numbers: [any Hashable] = [1, 2]
            let scripted: [String: Result<[any Hashable], LoadError>] = [
                "all": .success(numbers), "late": .failure(.offline),
            ]
            collectSpy.willReturn(scripted)
            let lastPage = [3, 4]
            let uniqueNumbers: Set = [5]

            let collected = double.collect(
                .success(1),
                .failure(.offline),
                last: .success(lastPage),
                named: ["none": .success(nil), "six": .success(6)],
                unique: .success(uniqueNumbers)
            )

            let expected: [String: Result<[Int], LoadError>] = ["all": .success([1, 2]), "late": .failure(.offline)]
            #expect(collected == expected)
            let call = try #require(collectSpy.lastCall)
            #expect(call.results.count == 2)
            #expect(try call.results.first?.get() as? Int == 1)
            #expect(throws: LoadError.offline) { try call.results.last?.get() }
            #expect(try call.last?.get() as? [Int] == lastPage)
            let none = try #require(call.named["none"])
            #expect(try none.get() == nil)
            #expect(try call.named["six"]?.get() as? Int == 6)
            let recordedNumbers: Set<AnyHashable> = [5]
            #expect(try call.unique.get() == recordedNumbers)
        }
    }

    @Test("A Result of a Result, and one of a dictionary, are recorded and answered as the caller's type")
    func resultsHoldingResultsAndDictionariesAreRecordedAndAnswered() throws {
        let loader = makeLoaderSpy()
        let spyLoader = makeSpyLoader()
        for (indexSpy, double) in [(loader.indexSpy, loader as any Loader), (spyLoader.indexSpy, spyLoader)] {
            let ages = ["Ada": 36]
            let scripted: [String: any Hashable] = ["Alan": 41]

            let failed = double.index(.success(.failure(.offline)), .success(ages))
            indexSpy.willReturn(.success(.success(scripted)))
            let indexed = double.index(.success(.success(1)), .success(ages))

            #expect(failed == .failure(.offline))
            let expected = ["Alan": 41]
            #expect(indexed == .success(.success(expected)))
            let first = try #require(indexSpy.calls.first)
            let recorded = try first.nested.get()
            #expect(throws: LoadError.offline) { try recorded.get() }
            let last = try #require(indexSpy.lastCall)
            #expect(try last.nested.get().get() as? Int == 1)
            #expect(try last.named.get()["Ada"] as? Int == 36)
        }
    }

    @Test("A Result taken inout, alone or in a container, is written back as the caller's type")
    func inoutResultIsWrittenBack() throws {
        let loader = makeLoaderSpy()
        let spyLoader = makeSpyLoader()
        for (retrySpy, double) in [(loader.retrySpy, loader as any Loader), (spyLoader.retrySpy, spyLoader)] {
            retrySpy.willAnswerChanging { input in
                input.earlier?.append(input.result)
                input.result = .success(2)
            }
            let firstTries: [Result<Int, LoadError>] = [.success(1)]
            // `var` because the call takes them `inout`.
            var (result, earlier) = (Result<Int, LoadError>.failure(.offline), Optional(firstTries))

            double.retry(&result, &earlier)

            #expect(result == .success(2))
            let expectedEarlier: [Result<Int, LoadError>] = [.success(1), .failure(.offline)]
            #expect(earlier == expectedEarlier)
            #expect(throws: LoadError.offline) { try retrySpy.lastCall?.result.get() }
        }
    }

    @Test("An actor's Result is recorded and answered")
    func actorResultIsRecordedAndAnswered() async throws {
        let vault = SpyVault(open: .success("gold"))
        let key: Result<String, LoadError> = .success("key")

        let opened = await vault.open(key)

        #expect(opened == .success("gold"))
        #expect(try vault.openSpy.lastCall?.get() as? String == "key")
    }

    #if swift(>=6.2) && (os(macOS) || os(Linux))
        @Test("A scripted Result of another type stops the test, naming the spy and both types")
        func wrongTypeInResultStopsTheTest() async throws {
            let result = await #expect(processExitsWith: .failure, observing: Self.standardError) {
                let loader = makeLoaderSpy()
                loader.loadSpy.willReturn(.success("one"))
                let _: Result<Int, LoadError> = loader.load("count")
            }

            let output = String(bytes: try #require(result).standardErrorContent, encoding: .utf8) ?? ""
            #expect(output.contains("@GenerateSpies: loadSpy answered String, not Int"))
        }

        @Test("An inout Result changed to another type stops the test, naming the argument and both types")
        func wrongTypeInInoutResultStopsTheTest() async throws {
            let result = await #expect(processExitsWith: .failure, observing: Self.standardError) {
                let loader = makeLoaderSpy()
                loader.retrySpy.willAnswerChanging { input in input.result = .success("two") }
                // `var` because the call takes them `inout`.
                var (number, earlier) = (Result<Int, LoadError>.success(1), [Result<Int, LoadError>]?.none)
                loader.retry(&number, &earlier)
            }

            let output = String(bytes: try #require(result).standardErrorContent, encoding: .utf8) ?? ""
            #expect(output.contains("@GenerateSpies: retrySpy changed 'result' to String, not Int"))
        }
    #endif
}

private enum LoadError: Error {
    case offline
}

private func makeLoaderSpy() -> LoaderSpy {
    LoaderSpy(load: .success(1), fetch: .success(2.5), collect: [:], index: .failure(.offline))
}

private func makeSpyLoader() -> SpyLoader {
    SpyLoader(load: .success(1), fetch: .success(2.5), collect: [:], index: .failure(.offline))
}

@GenerateSpies
private protocol Loader {
    func finish<Value: Decodable>(_ result: Result<Value, any Error>, for key: String)
    func load<Value: Decodable>(_ key: String) -> Result<Value, LoadError>
    func cached<Value>(_ key: String) -> Result<Value, LoadError>?
    func fetch<Value: Sendable>(_ key: String) async throws -> Swift.Result<Value, LoadError>
    func note<Value>(_ result: @autoclosure () throws -> Result<Value, LoadError>) rethrows
    func collect<Value: Hashable>(
        _ results: Result<Value, LoadError>...,
        last: Result<[Value], LoadError>?,
        named: [String: Result<Value?, LoadError>],
        unique: Result<Set<Value>, LoadError>
    ) -> [String: Result<[Value], LoadError>]
    func index<Value: Hashable>(
        _ nested: Result<Result<Value, LoadError>, LoadError>,
        _ named: Result<[String: Value], LoadError>
    ) -> Result<Result<[String: Value], LoadError>, LoadError>
    func retry<Value>(_ result: inout Result<Value, LoadError>, _ earlier: inout [Result<Value, LoadError>]?)
}

@GenerateSpies
private final class SpyLoader: Loader {
    @Spied func finish<Value: Decodable>(_ result: Result<Value, any Error>, for key: String)
    @Spied func load<Value: Decodable>(_ key: String) -> Result<Value, LoadError>
    @Spied func cached<Value>(_ key: String) -> Result<Value, LoadError>?
    @Spied func fetch<Value: Sendable>(_ key: String) async throws -> Swift.Result<Value, LoadError>
    @Spied func note<Value>(_ result: @autoclosure () throws -> Result<Value, LoadError>) rethrows
    @Spied func collect<Value: Hashable>(
        _ results: Result<Value, LoadError>...,
        last: Result<[Value], LoadError>?,
        named: [String: Result<Value?, LoadError>],
        unique: Result<Set<Value>, LoadError>
    ) -> [String: Result<[Value], LoadError>]
    @Spied func index<Value: Hashable>(
        _ nested: Result<Result<Value, LoadError>, LoadError>,
        _ named: Result<[String: Value], LoadError>
    ) -> Result<Result<[String: Value], LoadError>, LoadError>
    @Spied func retry<Value>(_ result: inout Result<Value, LoadError>, _ earlier: inout [Result<Value, LoadError>]?)
}

@GenerateSpies
private actor SpyVault {
    @Spied func open<Value: Sendable>(_ key: Result<Value, LoadError>) async -> Result<Value, LoadError>
}

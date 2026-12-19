//
//  AcceptedThrowingDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of function that throws its generic parameter or rethrows the macros must accept,
/// on protocols, actor protocols and classes, and the keyword names and implicitly unwrapped
/// values those shapes brought to light in functions that don't throw.
extension ExpansionTests {
    static let throwingAccepted: [Accepted] = [
        Accepted(
            name: "a typed throws of a generic parameter, and metatypes of generic parameters",
            source: """
                @GenerateSpies
                final class SpyStore: DetailedStore {
                    @Spied func load<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
                    @Spied func save<Failure: Error & Sendable>(as failure: Failure.Type) throws(Failure)
                    @Spied func describe<Value>(_ type: Value.Type)
                    @Spied func inspect<Model: Record>(_ type: Model.Type)
                    @Spied func halt<Never: Swift.Error>(as failure: Never.Type) throws(Never)
                    @Spied func reset<Error: Swift.Error>(as failure: Error.Type) throws(Error)
                    @Spied func peek<Failure: Error>(as failure: `Failure`.Type) throws(`Failure`)
                    @Spied func probe<`Failure`: Error>(as failure: Failure.Type) throws(Failure)
                    @Spied func decode<Value, Failure: Error>(as type: Failure.Type) throws(Failure) -> Value
                    @Spied static func fetch<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure)
                }

                @GenerateSpies
                actor SpyArchive: Archive {
                    @Spied func open<Failure: Error>(_ name: String, as failure: Failure.Type) throws(Failure) -> Int
                }

                @GenerateSpies
                protocol Store {
                    func load<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure) -> String
                    func decode<Value, Failure: Error>(as type: Failure.Type) throws(Failure) -> Value
                    static func fetch<Failure: Error>(_ key: String, as failure: Failure.Type) throws(Failure)
                }

                @GenerateSpies
                protocol Archive: Actor {
                    func open<Failure: Error>(_ name: String, as failure: Failure.Type) throws(Failure) -> Int
                }
                """
        ),
        Accepted(
            name: "rethrows: every closure shape, two closures and label overloads, in a class and an actor",
            source: """
                @GenerateSpies
                final class SpyBatch: DetailedBatch {
                    @Spied func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
                    @Spied func each(_ body: (String) throws -> Void) rethrows
                    @Spied func map<Element>(_ transform: (String) throws -> Element) rethrows -> [Element]
                    @Spied func flush(
                        limit: Int,
                        _ progress: @escaping @Sendable (Int) async throws -> Void
                    ) async rethrows -> Int
                    @Spied func finish(then cleanup: (() throws -> Void)?) rethrows
                    @Spied func retry(
                        times: Int,
                        _ attempt: () throws -> Void,
                        recover: (any Error) throws -> Void
                    ) rethrows
                    @Spied func guarded(_ step: () throws(BatchError) -> Void) rethrows
                    @Spied func undo(first step: () throws -> Void, times: Int) rethrows
                    @Spied func undo(second step: () throws -> Void, times: Int) rethrows
                    @Spied func schedule(_ work: () throws -> Void, then done: @escaping @Sendable () -> Void) rethrows
                    @Spied func relay(first_second step: () throws -> Void, third next: () throws -> Void) rethrows
                    @Spied func relay(first step: () throws -> Void, second_third next: () throws -> Void) rethrows
                    @Spied func rerun(`default` step: () throws -> Void, times: Int) rethrows
                    @Spied func rerun(again step: () throws -> Void, times: Int) rethrows
                    @Spied func pace(first step: () throws -> Void, times: Int, limit: Int) rethrows
                    @Spied func pace(times: Int, first step: () throws -> Void, limit: Int) rethrows
                    @Spied func close(
                        _ body: Optional<() throws -> Void>,
                        sizes: [Int],
                        code: Swift.Int,
                        after: Swift.Optional<() throws -> Void>,
                        finally: `Swift`.`Optional`<() throws -> Void>
                    ) rethrows
                    @Spied func notify(_ body: (() throws -> Void)!, done: FollowUp?) rethrows
                    @Spied func signal(
                        _ work: () throws -> Void,
                        after done: @escaping @Sendable () throws(Swift.Never) -> Void,
                        note: String!
                    ) rethrows
                    @Spied func wait<Never: Error>(_ step: () throws(Never) -> Void) rethrows
                    @Spied func settle(
                        _ work: () throws -> Void,
                        after done: @escaping @Sendable () throws(`Never`) -> Void,
                        finally last: @escaping @Sendable () throws(Swift.`Never`) -> Void,
                        then next: @escaping @Sendable () throws((Never)) -> Void
                    ) rethrows
                }

                @GenerateSpies
                actor SpyDiary: Diary {
                    @Spied func append(_ entry: String, then body: @Sendable () throws -> Void) rethrows -> Int
                }

                @GenerateSpies
                protocol Batch {
                    func withTransaction(named name: String, _ body: () throws -> Void) rethrows -> Int
                    func undo(first step: () throws -> Void, times: Int) rethrows
                    func undo(second step: () throws -> Void, times: Int) rethrows
                    func notify(_ body: (() throws -> Void)!, done: FollowUp?) rethrows
                    func greet(
                        _ name: String!,
                        then step: @escaping () throws(Never) -> Void,
                        _ work: () throws -> Void
                    ) rethrows
                    func chain(_ work: () throws -> Void, then steps: () -> Void...) rethrows
                }

                @GenerateSpies
                protocol Chronicle: Actor {
                    func write(_ entry: String, then body: @Sendable () throws -> Void) rethrows
                }
                """
        ),
        Accepted(
            name: "names in backticks, an overload of one, and implicitly unwrapped values, without rethrows",
            source: """
                @GenerateSpies
                final class SpyLedger: Ledger {
                    @Spied func `repeat`(_ count: Int)
                    @Spied func `return`() -> Int
                    @Spied func `self`() -> Int
                    @Spied func understudySelfAnswer() -> Int
                    @Spied func move(return: Int)
                    @Spied func run(return: Int, _ body: () throws -> Void) rethrows
                    @Spied func post(first entry: String)
                    @Spied func `post`(second entry: String)
                    @Spied func label() -> String!
                    @Spied func greet(_ name: String!)
                    @Spied func value<Value>() -> Value!
                }

                @GenerateSpies
                protocol Ledger {
                    func `repeat`(_ count: Int)
                    func `return`() -> Int
                    func `self`() -> Int
                    func understudySelfAnswer() -> Int
                    func move(return: Int)
                    func run(return: Int, _ body: () throws -> Void) rethrows
                    subscript(return: Int) -> Int { get }
                    func post(first entry: String)
                    func `post`(second entry: String)
                    func label() -> String!
                    func greet(_ name: String!)
                    func value<Value>() -> Value!
                }
                """
        ),
        Accepted(
            name: "rethrows closures read by name: Never under another name, and types named Never or Optional",
            source: """
                @GenerateSpies
                protocol Courier {
                    func deliver(
                        _ parcel: String,
                        _ work: () throws -> Void,
                        then done: @escaping () throws(Nothing) -> Void
                    ) rethrows
                    func hold(_ work: () throws -> Void, then done: @escaping () throws(Never) -> Void) rethrows
                    func pass(_ parcel: String, _ work: () throws -> Void, next: Optional<() throws -> Void>) rethrows
                }
                """
        ),
    ]
}

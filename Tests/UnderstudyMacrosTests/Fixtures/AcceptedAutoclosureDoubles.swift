//
//  AcceptedAutoclosureDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of `@autoclosure` parameter the macros must accept, on protocols, actor protocols,
/// classes and actors. `AutoclosureParameterTests` builds each one.
extension ExpansionTests {
    static let autoclosureAccepted: [Accepted] = [
        Accepted(
            name: "autoclosures: alone, among others, throwing, async, generic and next to an inout parameter",
            source: """
                @GenerateSpies
                protocol Log {
                    static func note(_ text: @autoclosure () -> String)
                    func log(_ message: @autoclosure () -> String)
                    func record(_ message: @autoclosure () -> String, level: Int) -> Bool
                    func keep(_ make: @autoclosure @escaping () -> @Sendable () -> Int)
                    func adopt(_ make: @autoclosure () -> Maker)
                    func save(_ value: @autoclosure () throws -> Int) throws -> Int
                    func parse(_ value: @autoclosure () throws(LogError) -> Int) throws(LogError)
                    func validate(_ level: @autoclosure () throws(LogError) -> Int) throws((LogError))
                    func check(_ value: @autoclosure () throws -> Int) rethrows
                    func attempt(_ work: () throws -> Void, _ value: @autoclosure () throws -> Int) rethrows
                    func send(_ value: @autoclosure (() -> Int)) async
                    func fetch(_ value: @autoclosure () async throws -> Int, page: Int) async throws -> Int
                    func append(_ text: inout String, _ suffix: @autoclosure () -> String)
                    func pick<Value>(_ value: @autoclosure () -> Value, or other: @autoclosure () -> [Value]) -> Value
                }

                @GenerateSpies
                final class SpyLog: Log {
                    @Spied static func note(_ text: @autoclosure () -> String)
                    @Spied func log(_ message: @autoclosure () -> String)
                    @Spied func record(_ message: @autoclosure () -> String, level: Int) -> Bool
                    @Spied func keep(_ make: @autoclosure @escaping () -> @Sendable () -> Int)
                    @Spied func adopt(_ make: @autoclosure () -> @Sendable () -> Int)
                    @Spied func save(_ value: @autoclosure () throws -> Int) throws -> Int
                    @Spied func parse(_ value: @autoclosure () throws(LogError) -> Int) throws(LogError)
                    @Spied func validate(_ level: @autoclosure () throws(LogError) -> Int) throws((LogError))
                    @Spied func check(_ value: @autoclosure () throws -> Int) rethrows
                    @Spied func attempt(_ work: () throws -> Void, _ value: @autoclosure () throws -> Int) rethrows
                    @Spied func send(_ value: @autoclosure (() -> Int)) async
                    @Spied func fetch(_ value: @autoclosure () async throws -> Int, page: Int) async throws -> Int
                    @Spied func append(_ text: inout String, _ suffix: @autoclosure () -> String)
                    @Spied func pick<Value>(
                        _ value: @autoclosure () -> Value,
                        or other: @autoclosure () -> [Value]
                    ) -> Value
                }
                """
        ),
        Accepted(
            name: "an autoclosure that throws the generic error its function throws, named Error",
            source: """
                @GenerateSpies
                protocol Altimeter {
                    func read<Error: Swift.Error>(
                        _ level: @autoclosure () throws(Error) -> Int,
                        as failure: Error.Type
                    ) throws(Error)
                }

                @GenerateSpies
                final class SpyAltimeter: Altimeter {
                    @Spied func read<Error: Swift.Error>(
                        _ level: @autoclosure () throws(Error) -> Int,
                        as failure: Error.Type
                    ) throws(Error)
                }
                """
        ),
        Accepted(
            name: "autoclosures on an actor, under a global actor and in an init",
            source: """
                @GenerateSpies
                protocol Journal: Actor {
                    func write(_ text: @autoclosure () -> String)
                }

                @GenerateSpies
                actor SpyJournal: Journal {
                    @Spied func write(_ text: @autoclosure () -> String)
                }

                @MainActor
                @GenerateSpies
                protocol Banner {
                    func show(_ text: @autoclosure () -> String)
                }

                @GenerateSpies
                protocol Report {
                    init(title: @autoclosure () -> String)
                    init(checking title: @autoclosure () throws(LogError) -> String) throws(LogError)
                    init?(loading title: @autoclosure () async throws -> String, page: Int) async throws
                }
                """
        ),
    ]
}

//
//  AcceptedResultDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every place a `Result` of a generic parameter can stand that the macros must accept, on
/// protocols, classes and actors. `GenericResultTests` builds each one.
extension ExpansionTests {
    static let resultsAccepted: [Accepted] = [
        Accepted(
            name: "Results of a generic parameter, taken, answered, inout and in every container",
            source: """
                @GenerateSpies
                protocol Loader {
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
                    func retry<Value>(
                        _ result: inout Result<Value, LoadError>,
                        _ earlier: inout [Result<Value, LoadError>]?
                    )
                }

                @GenerateSpies
                final class SpyLoader: Loader {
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
                    @Spied func retry<Value>(
                        _ result: inout Result<Value, LoadError>,
                        _ earlier: inout [Result<Value, LoadError>]?
                    )
                }

                @GenerateSpies
                actor SpyVault {
                    @Spied func open<Value: Sendable>(
                        _ key: Result<Value, LoadError>
                    ) async -> Result<Value, LoadError>
                }
                """
        )
    ]
}

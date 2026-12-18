//
//  AcceptedThrowingDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of function that throws its generic parameter the macros must accept, on
/// protocols, actor protocols, classes and actors.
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
        )
    ]
}

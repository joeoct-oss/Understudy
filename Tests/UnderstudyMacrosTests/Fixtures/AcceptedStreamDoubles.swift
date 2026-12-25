//
//  AcceptedStreamDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every double with a stream that the macros must accept, on protocols, classes and actors.
/// `StreamSpyTests` builds and feeds each one, except a bare `Error`, since `ExistentialAny` warns
/// about it here: `streamsWithABareErrorAreFed`, in the plugin fixture SameAndLocalPackages, does.
extension ExpansionTests {
    static let streamsAccepted: [Accepted] = [
        Accepted(
            name: "functions and subscripts that return streams, in every spelling",
            source: """
                @GenerateSpies
                protocol Ticker {
                    func prices(for symbol: String) -> AsyncStream<Int>
                    func trades() async throws -> AsyncThrowingStream<Int, any Error>
                    func offers() -> Swift.AsyncThrowingStream<Int, Swift.Error>
                    func levels() -> `_Concurrency`.`AsyncStream`<[String: Int]>
                    static func pulses() -> AsyncStream<Void>
                    static func beats() -> AsyncThrowingStream<Int, Error>
                    subscript(symbol: String) -> AsyncStream<Int> { get set }
                }
                """
        ),
        Accepted(
            name: "streams of a class and an actor",
            source: """
                @GenerateSpies
                final class SpyTicker: Ticker {
                    @Spied func prices(for symbol: String) -> AsyncStream<Int>
                    @Spied static func pulses() -> AsyncStream<Int>
                    subscript(symbol: String) -> AsyncStream<Int> { @Spied get {} }
                }

                @GenerateSpies
                actor SpyMeter: Meter {
                    @Spied func readings() -> AsyncThrowingStream<Int, any Error>
                }
                """
        ),
    ]
}

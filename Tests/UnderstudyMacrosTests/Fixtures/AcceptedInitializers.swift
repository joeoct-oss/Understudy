//
//  AcceptedInitializers.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of failable `init` the macros must accept: `init?` and `init!`, throwing, typed
/// throws, async and async throwing (typed and untyped), on a plain protocol, an actor protocol
/// and one under a global actor, and `nonisolated` with and without a global actor.
/// `FailableInitRequirementTests` builds each one, and `NonsendingMemberTests` the
/// `nonisolated(nonsending)` one.
extension ExpansionTests {
    static let initializerAccepted: [Accepted] = [
        Accepted(
            name: "failable inits: init? and init!, throwing, typed throws, async and async throwing",
            source: """
                @GenerateSpies
                protocol Document {
                    init?(contents: String)
                    func title() -> String
                }

                @GenerateSpies
                protocol Archive: Sendable {
                    init?(path: String) throws
                    init?(index: Int) throws(ArchiveError)
                    init?(remote: String) async
                    init?(mirror: String) async throws
                    init?(shard: Int) async throws(ArchiveError)
                    func size() -> Int
                }

                @GenerateSpies
                protocol Ticket {
                    init!(code: String)
                }
                """
        ),
        Accepted(
            name: "failable inits on an actor, under a global actor, and nonisolated",
            source: """
                @GenerateSpies
                protocol Vault: Actor {
                    init?(owner: String)
                    func total() -> Int
                }

                @MainActor
                @GenerateSpies
                protocol Poster {
                    init?(text: String)
                    func isShown() -> Bool
                }

                @GenerateSpies
                protocol Receipt {
                    nonisolated init?(amount: Int)
                    func total() -> Int
                }

                @GenerateSpies
                protocol Till: Actor {
                    nonisolated(nonsending) init?(owner: String) async
                    func balance() -> Int
                }
                """
        ),
    ]
}

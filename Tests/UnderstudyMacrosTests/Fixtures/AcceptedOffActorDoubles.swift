//
//  AcceptedOffActorDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Protocols on a global actor with requirements off it, `async` and not, which the macro must
/// accept. `TopLevelProtocolSpyTests` builds and calls such spies.
extension ExpansionTests {
    static let offActorAccepted: [Accepted] = [
        Accepted(
            name: "a main-actor protocol with requirements off the main actor",
            source: """
                @GenerateSpies
                @MainActor
                protocol Easel {
                    nonisolated static func town() -> String
                    nonisolated subscript(row: Int) -> String { get }
                    nonisolated func title() -> String
                    @StoreroomActor static func keys() -> Int
                    @StoreroomActor subscript(crate: Int) -> Int { get }
                    @StoreroomActor func crates() -> Int
                }
                """
        ),
        Accepted(
            name: "a main-actor protocol with async requirements off the main actor",
            source: """
                @GenerateSpies
                @MainActor
                protocol Planetarium {
                    nonisolated static func town() async -> String
                    nonisolated subscript(row: Int) -> String { get async }
                    nonisolated func title() async -> String
                    @StoreroomActor static func keys() async -> Int
                    @StoreroomActor subscript(crate: Int) -> Int { get async }
                    @StoreroomActor func stars() async -> Int
                }
                """
        ),
    ]
}

//
//  AcceptedConstrainedDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every place a generic parameter constrained to a class can stand that the macros must accept,
/// and the protocols they must tell from one. `ClassConstrainedGenericTests` builds each one.
extension ExpansionTests {
    static let constraintsAccepted: [Accepted] = [
        Accepted(
            name: "a generic parameter constrained to a class, taken, answered, inout, in containers and as some",
            source: """
                @GenerateSpies
                protocol Choir {
                    func admit<Record: PersonRecord>(_ record: Record, guest: Record?, host: Record!)
                    func chair<Record: PersonRecord>() -> Record
                    func find<Record: PersonRecord>(_ name: String) -> Record?
                    func last<Record: PersonRecord>() -> Record!
                    func sort<Record: PersonRecord>(
                        _ records: [Record],
                        byName: [String: Record],
                        first: (Record, Int),
                        last: Result<Record, any Error>
                    ) -> [Record]
                    func awaitNext<Record: PersonRecord>(_ arrival: @escaping (Record) -> Void)
                    func replace<Record: PersonRecord>(_ record: inout Record)
                    func greet(_ record: some PersonRecord)
                    func seat<Record: PersonRecord & AnyObject>(_ record: Record)
                    func dismiss(_ record: some (PersonRecord))
                }

                @GenerateSpies
                final class SpyChoir: Choir {
                    @Spied func admit<Record: PersonRecord>(_ record: Record, guest: Record?, host: Record!)
                    @Spied func chair<Record: PersonRecord>() -> Record
                    @Spied func find<Record: PersonRecord>(_ name: String) -> Record?
                    @Spied func last<Record: PersonRecord>() -> Record!
                    @Spied func sort<Record: PersonRecord>(
                        _ records: [Record],
                        byName: [String: Record],
                        first: (Record, Int),
                        last: Result<Record, any Error>
                    ) -> [Record]
                    @Spied func awaitNext<Record: PersonRecord>(_ arrival: @escaping (Record) -> Void)
                    @Spied func replace<Record: PersonRecord>(_ record: inout Record)
                    @Spied func greet(_ record: some PersonRecord)
                    @Spied func seat<Record: PersonRecord & AnyObject>(_ record: Record)
                    @Spied func dismiss(_ record: some (PersonRecord))
                }
                """
        ),
        Accepted(
            name: "a generic parameter constrained to a class that has the name of one of Swift's protocols",
            source: """
                @GenerateSpies
                protocol Stage {
                    func cast<Lead: UnderstudyTests.Actor>(_ lead: Lead)
                    func print<Program: Iterable>(_ program: Program)
                }

                @GenerateSpies
                final class SpyStage: Stage {
                    @Spied func cast<Lead: UnderstudyTests.Actor>(_ lead: Lead)
                    @Spied func print<Program: Iterable>(_ program: Program)
                }
                """
        ),
        Accepted(
            name: "a generic parameter constrained to a generic class",
            source: """
                @GenerateSpies
                protocol Cellar {
                    func swap<Box: Cask<Int>>(_ box: Box) -> Box?
                }

                @GenerateSpies
                final class SpyCellar: Cellar {
                    @Spied func swap<Box: Cask<Int>>(_ box: Box) -> Box?
                }
                """
        ),
        Accepted(
            name: "a generic parameter constrained to a protocol, a ~Copyable one too",
            source: """
                @GenerateSpies
                protocol FilingDesk {
                    func file<Item: Headed>(_ item: Item)
                    func compare<Item: Equatable>(_ item: Item)
                    func duplicate<Item: Copyable>(_ item: Item)
                    func stack(_ item: some (Headed))
                    func explain<Problem: LocalizedError>(_ problem: Problem)
                    func shred<Item: NSObjectProtocol>(_ item: Item)
                }

                @GenerateSpies
                protocol AliasDesk {
                    func file<Item: Titled>(_ item: Item)
                    func compare<Item: Matched>(_ item: Item)
                }

                @GenerateSpies
                protocol LoadingDock {
                    func load<Item: Freight>(_ item: Item)
                }

                @GenerateSpies
                final class SpyLoadingDock: LoadingDock {
                    @Spied func load<Item: Freight>(_ item: Item)
                }

                @GenerateSpies
                protocol TrayDesk {
                    func empty<Pile: Tray<Int>>(_ pile: Pile)
                }
                """
        ),
    ]
}

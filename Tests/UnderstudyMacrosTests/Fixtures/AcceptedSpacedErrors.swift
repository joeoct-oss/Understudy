//
//  AcceptedSpacedErrors.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Types with comments, backticks and parentheses in them, which the macros must read as the
/// types they are. `SpacedErrorTypeTests` builds each one but those of the last protocol:
/// swift-format takes the spaces alone out of a source file, so `SpacedErrorTypeExpansionTests`
/// reads the text for those.
extension ExpansionTests {
    static let spacedErrorsAccepted: [Accepted] = [
        Accepted(
            name: "types with comments, backticks and parentheses in them",
            source: """
                @GenerateSpies
                protocol StrongBox {
                    func lock() throws(Swift
                        // The type in it.
                        .Never)
                    func close() throws(`Never`)
                    func seal() throws((Never))
                    func save() throws(any `Error`)
                    func send() throws((any Error))
                    func sync() throws(any Swift
                        // The type in it.
                        .Error)
                    func log(
                        _ text:
                            @autoclosure () throws(Strongroom
                            // The type in it.
                            .JamError) -> String
                    ) throws(Strongroom.JamError)
                    func run(
                        _ body: () throws -> Void,
                        then done:
                            @escaping () throws(Swift
                            // The type in it.
                            .Never) -> Void
                    ) rethrows
                    func alarms() -> AsyncThrowingStream<Int, any `Error`>

                    func contents<Item>() -> [Swift
                        // The type in it.
                        .String: Item]
                }

                @GenerateSpies
                final class SpyStrongBox: StrongBox {
                    @Spied func lock() throws(Swift
                        // The type in it.
                        .Never)
                    @Spied func close() throws(`Never`)
                    @Spied func seal() throws((Never))
                    @Spied func save() throws(any `Error`)
                    @Spied func send() throws((any Error))
                    @Spied func sync() throws(any Swift
                        // The type in it.
                        .Error)
                    @Spied func log(
                        _ text:
                            @autoclosure () throws(Strongroom
                            // The type in it.
                            .JamError) -> String
                    ) throws(Strongroom
                        .JamError)
                    @Spied func run(
                        _ body: () throws -> Void,
                        then done:
                            @escaping () throws(Swift
                            // The type in it.
                            .Never) -> Void
                    )
                        rethrows
                    @Spied func alarms() -> AsyncThrowingStream<Int, any `Error`>

                    @Spied func contents<Item>() -> [Swift
                        // The type in it.
                        .String: Item]
                }

                @GenerateSpies
                protocol RowDrawer {
                    subscript(row: Int) -> Int {
                        get throws(Swift
                            // The type in it.
                            .Never)
                    }
                }

                @GenerateSpies
                protocol CoinTray {
                    func pair<Item>() -> (
                        // The type in it.
                        Item,
                        Int
                    )
                    func outcome<Item>()
                        -> Result<
                            // The type in it.
                            Item, Strongroom.JamError
                        >
                    func swap<Item>(
                        _ pair:
                            inout (
                                // The type in it.
                                Item,
                                Int
                            )
                    )
                }

                @GenerateSpies
                final class SpyCoinTray: CoinTray {
                    @Spied func pair<Item>() -> (
                        // The type in it.
                        Item,
                        Int
                    )
                    @Spied func outcome<Item>()
                        -> Result<
                            // The type in it.
                            Item, Strongroom.JamError
                        >
                    @Spied func swap<Item>(
                        _ pair:
                            inout (
                                // The type in it.
                                Item,
                                Int
                            )
                    )
                }

                @GenerateSpies
                protocol Vestibule {
                    func open<Failure: Error>(as failure: Failure.Type) throws((Failure)) -> Int
                }

                @GenerateSpies
                final class SpyVestibule: Vestibule {
                    @Spied func open<Failure: Error>(as failure: Failure.Type) throws((Failure)) -> Int
                }

                @GenerateSpies
                protocol Turnstile {
                    func shut() throws(Swift.`Never`)
                    func halt() throws((Swift.Never))
                    func pass() throws((any Error & Sendable))
                    // swift-format joins the two lines with any other comment.
                    // swift-format-ignore: NoBlockComments
                    func upgrade<Pass>(
                        _ kind:
                            inout Pass /* The type in it,
                            over two lines. */.Type
                    )
                }

                @GenerateSpies
                final class SpyTurnstile: Turnstile {
                    @Spied func shut() throws(Swift.`Never`)
                    @Spied func halt() throws((Swift.Never))
                    @Spied func pass() throws((any Error & Sendable))
                    // swift-format joins the two lines with any other comment.
                    // swift-format-ignore: NoBlockComments
                    @Spied func upgrade<Pass>(
                        _ kind:
                            inout Pass /* The type in it,
                            over two lines. */.Type
                    )
                }

                @GenerateSpies
                protocol Latch {
                    init(key: Int) throws(Swift
                        // The type in it.
                        .Never)
                }
                """
        ),
        Accepted(
            name: "every spelling of Never and any Error, those with only spaces in them too",
            source: """
                @GenerateSpies
                protocol Vault {
                    func lock() throws(Never)
                    func close() throws(Swift.Never)
                    func seal() throws(Swift . Never)
                    func bar() throws(Swift /* the module */ . Never)
                    func bolt() throws(Swift
                        .Never)
                    func latch() throws(`Never`)
                    func shut() throws(Swift.`Never`)
                    func fasten() throws((Never))
                    func secure() throws(( Swift . Never ))
                    func save() throws(any Error)
                    func send() throws(any  Error)
                    func sync() throws(any /* kind of */ Error)
                    func pay() throws(any Swift . Error)
                    func pass() throws((any Error))
                    func fetch() throws(any Error & Sendable)
                    func load() throws((any Swift.Sendable & Swift.Error))
                    func retype<Item>(_ kind: inout Item
                        .Type)
                }
                """
        ),
    ]
}

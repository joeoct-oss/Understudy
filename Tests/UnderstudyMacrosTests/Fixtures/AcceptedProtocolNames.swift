//
//  AcceptedProtocolNames.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of protocol name and parent the macros must accept: a name in backticks, a child
/// of one, a parent whose spy's label is a keyword, and a protocol with `@available`.
/// `ProtocolNameExpansionTests` checks the names the macro writes for them, and
/// `KeywordNameSpyTests` builds the first two.
extension ExpansionTests {
    static let protocolNameAccepted: [Accepted] = [
        Accepted(
            name: "a protocol named in backticks, and its child",
            source: """
                @GenerateSpies
                protocol `Dock` {
                    func moor(boat: String)
                }

                @GenerateSpies
                protocol `Pier`: `Dock` {
                    func tie(rope: String)
                }
                """
        ),
        Accepted(
            name: "a parent whose spy's label is a keyword",
            source: """
                @GenerateSpies
                protocol Class {
                    func enrol(student: String)
                }

                @GenerateSpies
                protocol Seminar: Class {
                    func discuss(topic: String)
                }
                """
        ),
        Accepted(
            name: "a protocol with @available",
            source: """
                @available(macOS 99, iOS 99, *)
                @GenerateSpies
                protocol Beacon {
                    func flash(times: Int)
                }
                """
        ),
        Accepted(
            name: "a protocol with @available under #if",
            source: """
                #if os(macOS)
                @available(macOS 99, *)
                #elseif os(iOS)
                @preconcurrency
                #else
                @available(*, deprecated)
                #endif
                @GenerateSpies
                protocol Lantern {
                    func glow(level: Int)
                }
                """
        ),
    ]
}

//
//  AcceptedProtocolNames.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of protocol name and parent the macros must accept: a name in backticks, a child of
/// one, a child of one named with its module, even a module named with a keyword, a child of a
/// protocol nested in a type, a parent whose spy's label is a keyword, protocols with each kind of
/// `@available`, and a requirement whose `@available` message is a multiline string, with each kind
/// of line ending. `ProtocolNameExpansionTests` checks the names the macro writes for them and
/// `AvailabilityExpansionTests` where it puts `@available`; `KeywordNameSpyTests`,
/// `AvailabilitySpyTests` and `LineEndingSpyTests` build and call them, all but two: the child of a
/// nested protocol, whose parent's forwarding protocol is an unavailable stand-in the compiler
/// stops it with, and the child of a module named with a keyword, since no test target can import
/// such a module.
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
            name: "a child of a parent named with its module, in backticks",
            source: """
                @GenerateSpies
                protocol Quay: Harbour.`Dock` {
                    func load(crate: String)
                }
                """
        ),
        Accepted(
            name: "a child of a parent named with a module whose name is a keyword",
            source: """
                @GenerateSpies
                protocol Chest: `repeat`.`Store` {
                    func lock(key: String)
                }
                """
        ),
        Accepted(
            name: "a child of a protocol nested in a type",
            source: """
                @GenerateSpies
                protocol Ticket: Account.Base {
                    func stamp(code: String)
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
            name: "protocols deprecated, renamed, obsoleted and unavailable",
            source: """
                @available(*, deprecated, message: "Keep notes in a journal")
                @GenerateSpies
                protocol Ledger {
                    func note(entry: Int)
                }

                @available(*, deprecated, renamed: "Pen")
                @GenerateSpies
                protocol Quill {
                    func write(words: Int)
                }

                @available(macOS, obsoleted: 99)
                @GenerateSpies
                protocol Sextant {
                    func sight(angle: Int)
                }

                @available(*, unavailable)
                @GenerateSpies
                protocol Wreck {
                    func sink(depth: Int)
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
            name: "protocols with @available that a child can't forward to, one named in backticks",
            source: """
                @available(macOS 99, *)
                @GenerateSpies
                protocol Kiln {
                    init(heat: Int)
                }

                @available(macOS 99, *)
                @GenerateSpies
                protocol `Forge` {
                    init(coal: Int)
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
        Accepted(
            name: "a protocol with @available under nested #if, and an #if with no @available",
            source: """
                #if os(macOS)
                #if compiler(>=6.0)
                @available(macOS 99, *)
                #else
                @preconcurrency
                #endif
                #endif
                #if DEBUG
                @preconcurrency
                #endif
                @GenerateSpies
                protocol Torch {
                    func burn(minutes: Int)
                }
                """
        ),
        Accepted(
            name: "a protocol a child can't forward to, with @available under #if",
            source: """
                #if os(macOS)
                @available(macOS 99, *)
                #endif
                @GenerateSpies
                protocol Kettle {
                    init(water: Int)
                }
                """
        ),
        Accepted(
            name: "a protocol with @available and a global actor",
            source: """
                @available(macOS 99, *)
                @MainActor
                @GenerateSpies
                protocol Signal {
                    func wave(flags: Int)
                }
                """
        ),
        Accepted(
            name: "a requirement whose @available message is a multiline string",
            source: """
                @GenerateSpies
                protocol Buoy {
                    @available(*, deprecated, message: \"""
                        Count the tide twice.
                        \""")
                    func bob(times: Int)
                }
                """
        ),
        Accepted(
            name: "a requirement whose multiline @available message opens with a Windows line ending",
            source: """
                @GenerateSpies
                protocol Buoy {
                    @available(*, deprecated, message: \"""\r
                        Count the tide twice.
                        \""")
                    func bob(times: Int)
                }
                """
        ),
        Accepted(
            name: "a requirement whose multiline @available message opens with a lone carriage return",
            source: """
                @GenerateSpies
                protocol Buoy {
                    @available(*, deprecated, message: \"""\r        Count the tide twice.
                        \""")
                    func bob(times: Int)
                }
                """
        ),
    ]
}

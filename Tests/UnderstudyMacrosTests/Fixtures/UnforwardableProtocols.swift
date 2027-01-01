//
//  UnforwardableProtocols.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Protocols a child's spy can't forward to, one for each reason its message gives, and ones it can
/// that look like them.
extension ExpansionTests {
    /// How a protocol whose spy can't be forwarded to opens, and why it can't.
    static let unforwardable = [
        ("protocol Repository {\n    associatedtype Item", "'Repository' has associated types"),
        ("protocol Store: Actor {", "'Store' is an actor protocol"),
        ("enum Shop {\n@GenerateSpies\nprotocol Repository {", "'Repository' is declared inside another type"),
        (
            "@MainActor\nprotocol Account: Identifiable {\n    var id: Int { get }",
            "'Account' declares the 'id' of 'Identifiable' under a global actor"
        ),
        (
            "@MainActor\nprotocol Easel {\n    nonisolated func title() -> String",
            "'Easel' declares 'title' off its own global actor"
        ),
        (
            "@MainActor\nprotocol Gallery {\n    @StoreroomActor func crates() -> Int",
            "'Gallery' declares 'crates' off its own global actor"
        ),
        // A type alias of the protocol's own actor: the macro sees only its name.
        (
            "@MainActor\nprotocol Foyer {\n    @UIActor func welcome() -> String",
            "'Foyer' declares 'welcome' off its own global actor"
        ),
        (
            "@MainActor\nprotocol Museum {\n    associatedtype Item\n    nonisolated func title() -> String",
            "'Museum' has associated types"
        ),
        (
            "protocol Gauge: Identifiable {\n    func matches(_ other: ID) -> Bool",
            "'Gauge' names the 'ID' of 'Identifiable' in 'matches'"
        ),
        (
            "protocol Dial: Identifiable where ID: Sendable {\n    var id: Int { get }\n"
                + "    func matches(_ other: ID) -> Bool",
            "'Dial' names the 'ID' of 'Identifiable' in 'matches'"
        ),
    ]

    /// Requirements of an `Identifiable` protocol that spell something other than its `ID` type
    /// that way.
    static let otherUsesOfTheNameID = [
        "func find(ID: Int) -> Bool", "func find(by ID: Int) -> Bool", "func ID() -> Bool", "var ID: Int { get }",
        "func find(_ row: Row.ID) -> Bool", "func find<ID>(_ other: ID) -> Bool",
    ]
}

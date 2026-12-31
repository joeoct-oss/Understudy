//
//  GenericParameterExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// The generic parameters and typealiases a protocol's spy opens with, in the exact words the macro
/// writes. A spy that says `Hashable` twice, or puts parentheses where none are needed, builds and
/// behaves the same, so only its text shows it.
@Suite("A spy's generic parameters say what the protocol's associated types need, once")
struct GenericParameterExpansionTests {
    /// The members of an `Identifiable` protocol, and the parameters of its spy.
    static let identities = [
        ("associatedtype ID: Hashable", "<ID: Hashable>"),
        ("associatedtype ID: Swift.Hashable", "<ID: Swift.Hashable>"),
        ("associatedtype ID: Codable", "<ID: Swift.Hashable & Codable>"),
    ]

    /// The type an associated type is fixed to, and an optional of it in another one's constraint.
    static let fixedTypes = [
        ("Outer.Key", "Outer.Key?"),
        ("[Int]", "[Int]?"),
        ("[Int: String]", "[Int: String]?"),
        ("() -> Void", "(() -> Void)?"),
    ]

    /// The `where` clauses of an associated type after `Left` and `Right`, both sequences, and
    /// `Item`, and whether together they can fix one of them to a single type.
    static let clauses = [
        ("Left.Element == [Item]", false),
        ("Left.Element == [Int], Left.Element == Int", false),
        ("Left.Element == Int, Right.Element == Int", false),
        ("Left.Element == [Item], Left.Element == [Int]", true),
        ("Item == Left.Element, Left.Element == Int", true),
        ("Left.Element == [Item], Right.Element == Int, Left.Element == [Int]", true),
    ]

    @Test("The ID of an Identifiable protocol is Hashable, said once", arguments: identities)
    func identityIsHashableOnce(declaration: String, parameters: String) {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf: Identifiable {
                \(declaration)
                var id: ID { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class ShelfSpy\(parameters): Shelf {"))
    }

    @Test("An ID the protocol fixes gets a typealias, beside its other associated types")
    func fixedIdentityGetsATypealias() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf: Identifiable where ID == String {
                associatedtype Item
                var id: ID { get }
                var item: Item { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class ShelfSpy<Item>: Shelf {\n    typealias ID = String\n"))
    }

    @Test("A constraint names a fixed type in parentheses only when an optional needs them", arguments: fixedTypes)
    func fixedTypeIsWrittenInAConstraint(type: String, optional: String) {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf {
                associatedtype Item where Item == \(type)
                associatedtype Kind: Box<Item?>
                func kind() -> Kind
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class ShelfSpy<Kind: Box<\(optional)>>: Shelf {"))
    }

    @Test("Same-type clauses are refused only when together they can fix a generic parameter", arguments: clauses)
    func clausesThatFixAParameterAreRefused(clauses: String, areRefused: Bool) {
        let (_, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf {
                associatedtype Left: Sequence
                associatedtype Right: Sequence
                associatedtype Item
                associatedtype Other where \(clauses)
            }
            """
        )

        let areExplained = diagnostics.map { message in
            message.contains("can fix an associated type the spy keeps generic")
        }
        #expect(areExplained == (areRefused ? [true] : []))
    }

    @Test(
        "A protocol that constrains the ID but declares no id is refused, wherever the constraint is",
        arguments: ["associatedtype Item: Box<ID>", "associatedtype Item where Item == ID"]
    )
    func constrainedIdentityNeedsAnID(declaration: String) {
        let (_, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf: Identifiable {
                \(declaration)
                func item() -> Item
            }
            """
        )

        let expected = [
            "@GenerateSpies: 'Shelf' constrains the 'ID' of 'Identifiable' but declares no 'id', so its spy's 'id' "
                + "would be its ObjectIdentifier; declare 'var id: ID { get }' in 'Shelf'"
        ]
        #expect(diagnostics == expected)
    }

    @Test("On a global actor, the type of a nonisolated id is Sendable")
    func nonisolatedIdentityIsSendable() {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            @MainActor
            protocol Shelf: Identifiable {
                associatedtype Key: Hashable
                associatedtype Item
                nonisolated var id: Key { get }
                var item: Item { get }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class ShelfSpy<Key: Hashable & Swift.Sendable, Item>: Shelf {"))
    }

    @Test(
        "A static id, or a tuple's label spelled ID, gives the spy no parameter for the ID of Identifiable",
        arguments: ["static var id: ID? { get }", "var id: (row ID: Int, value: String) { get }"]
    )
    func otherIdentitiesAddNoParameter(property: String) {
        let (expanded, diagnostics) = ProtocolNameExpansionTests.expand(
            """
            @GenerateSpies
            protocol Shelf: Identifiable {
                \(property)
            }
            """
        )

        #expect(diagnostics.isEmpty)
        #expect(expanded.description.contains("final class ShelfSpy: Shelf"))
    }
}

//
//  AcceptedIdentifiableDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of `Identifiable` protocol the macros must accept: with and without an `id`, on
/// actors and global actors, and with the `ID` constrained, redeclared or fixed.
extension ExpansionTests {
    static let identifiableAccepted: [Accepted] = [
        Accepted(
            name: "a protocol that inherits Identifiable, with and without its module",
            source: """
                @GenerateSpies
                protocol Account: Identifiable, Swift.Identifiable, Base {
                    func balance() -> Int
                }
                """
        ),
        Accepted(
            name: "an actor protocol that inherits Identifiable",
            source: """
                @GenerateSpies
                protocol Vault: Actor, Identifiable {
                    var id: UUID { get set }
                    func balance() -> Int
                }
                """
        ),
        Accepted(
            name: "a protocol that inherits Swift.Identifiable and declares no id",
            source: """
                @GenerateSpies
                protocol Badge: Swift.Identifiable {
                    func title() -> String
                }
                """
        ),
        Accepted(
            name: "a main-actor protocol that inherits Identifiable and declares no id",
            source: """
                @GenerateSpies
                @MainActor
                protocol Shelf: Identifiable {
                    associatedtype Item
                    func first() -> Item?
                }
                """
        ),
        Accepted(
            name: "a main-actor id whose type a where clause fixes to another associated type",
            source: """
                @GenerateSpies
                @MainActor
                protocol Tally: Identifiable {
                    associatedtype Count: Hashable
                    associatedtype Key: Hashable where Key == Count
                    var id: Key { get }
                }
                """
        ),
        Accepted(
            name: "an Identifiable protocol with no id that constrains another type's ID",
            source: """
                @GenerateSpies
                protocol Store: Identifiable {
                    associatedtype Item: Identifiable where Item.ID == UUID
                    func items() -> [Item]
                }
                """
        ),
        Accepted(
            name: "an Identifiable protocol with no id that defaults an associated type to ID",
            source: """
                @GenerateSpies
                protocol Turnpike: Identifiable {
                    associatedtype Toll = ID
                    func toll() -> Toll?
                }
                """
        ),
        Accepted(
            name: "an Identifiable protocol with no id that fixes a type to a tuple with an ID label",
            source: """
                @GenerateSpies
                protocol Coupon: Identifiable {
                    associatedtype Code where Code == (ID: Int, value: String)
                    func code() -> Code?
                }
                """
        ),
        Accepted(
            name: "an Identifiable protocol that redeclares ID with a default and declares its id",
            source: """
                @GenerateSpies
                protocol Voucher: Identifiable {
                    associatedtype ID = UUID
                    var id: ID { get }
                }
                """
        ),
        Accepted(
            name: "an Identifiable protocol whose where clause fixes ID to another associated type",
            source: """
                @GenerateSpies
                protocol Crate: Identifiable where ID == Item {
                    associatedtype Item
                    var id: ID { get }
                }
                """
        ),
        Accepted(
            name: "an Identifiable protocol whose id names the ID it inherits",
            source: """
                @GenerateSpies
                protocol Satchel: Identifiable {
                    var id: ID { get }
                }
                """
        ),
        Accepted(
            name: "a main-actor Identifiable protocol whose id names the ID it inherits",
            source: """
                @MainActor
                @GenerateSpies
                protocol Kiosk: Identifiable {
                    associatedtype Model
                    var id: ID { get }
                    func model() -> Model
                }
                """
        ),
        Accepted(
            name: "a main-actor Identifiable protocol whose id is a member of an associated type",
            source: """
                @MainActor
                @GenerateSpies
                protocol Shipment: Identifiable {
                    associatedtype Cargo: Manifested
                    var id: Cargo.Key { get }
                }
                """
        ),
        Accepted(
            name: "a main-actor Identifiable protocol whose id is a member of an associated type a where clause fixes",
            source: """
                @MainActor
                @GenerateSpies
                protocol Consignment: Identifiable where Freight == Cargo {
                    associatedtype Cargo: Manifested
                    associatedtype Freight
                    var id: Freight.Key { get }
                }
                """
        ),
        Accepted(
            name: "an Identifiable child that fixes the ID of the id its parent declares",
            source: """
                @GenerateSpies
                protocol SavingsAccount: Account, Identifiable where ID == UUID {
                    func rate() -> Int
                }
                """
        ),
        Accepted(
            name: "Identifiable protocols whose requirements name the ID they inherit, or the one a where clause fixes",
            source: """
                @GenerateSpies
                protocol Odometer: Identifiable {
                    func matches(_ other: ID) -> Bool
                }

                @GenerateSpies
                protocol Tachometer: Identifiable {
                    static func owns(_ other: ID) -> Bool
                }

                @GenerateSpies
                protocol Keycard: Identifiable where ID == UUID {
                    var id: UUID { get }
                    func opens(_ door: ID) -> Bool
                }
                """
        ),
    ]
}

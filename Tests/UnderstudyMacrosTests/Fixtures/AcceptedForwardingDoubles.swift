//
//  AcceptedForwardingDoubles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Every shape of requirement that a protocol's spy passes on to a working fake, or can't.
/// `ProtocolSpyForwardingTests` and `ProtocolSpyForwardingShapesTests` build and run them.
extension ExpansionTests {
    static let forwardingAccepted: [Accepted] = [
        Accepted(
            name: "requirements a working fake gets: functions, properties, subscripts and generics",
            source: """
                @GenerateSpies
                protocol Shelving {
                    var label: String { get set }
                    var count: Int { get }
                    subscript(position: Int) -> String { get set }
                    subscript(named name: String) -> Int { get async throws(ShelvingError) }
                    func lend(_ title: String) async throws(ShelvingError)
                    func echo<Value: Equatable>(_ value: Value) -> Value
                    func find<Value>(_ title: String, as type: Value.Type) -> Value?
                    func tidy(_ title: inout String)
                    func count(_ title: String, into copies: inout Int) async throws
                    func each(_ body: (String) throws -> Void) rethrows
                    func check(_ condition: @autoclosure () throws -> Bool) throws
                    func close(_ completion: @escaping () -> Void)
                }
                """
        ),
        Accepted(
            name: "requirements a working fake can't get",
            source: """
                @GenerateSpies
                protocol Counting {
                    var total: Int { get async throws }
                    static func reset()
                    func next() -> Int
                    func sum(_ numbers: Int...) -> Tally
                    func keep(_ box: sending Box)
                    func log(_ message: @autoclosure @Sendable () -> String)
                }
                """
        ),
    ]
}

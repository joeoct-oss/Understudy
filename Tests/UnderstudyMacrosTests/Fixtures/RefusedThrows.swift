//
//  RefusedThrows.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The typed throws the macros refuse, each at the type or the parameter that keeps the spy from
/// writing it.
extension ExpansionTests {
    /// Each refused typed throw, with the message the macros give and the line and column it
    /// points to.
    static let refusedThrows: [Refused] = [
        refusedRequirement(
            "a rethrows function whose throwing closure's type is a name",
            "func run(_ body: Body) rethrows",
            "'run' rethrows a closure whose type is a name; write the type out or write it by hand",
            column: 17
        ),
        refusedRequirement(
            "a rethrows function that takes a closure that neither throws nor escapes",
            "func run(_ work: () throws -> Void, after finished: () -> Void) rethrows",
            "'run' takes 'finished', a closure its spy can't keep; make it @escaping or write it by hand",
            column: 54
        ),
        refusedRequirement(
            "a rethrows function that takes a throwing closure inout",
            "func run(_ work: () throws -> Void, _ body: inout () throws -> Void) rethrows",
            "'run' takes an inout parameter; write its double by hand",
            column: 48
        ),
        refusedRequirement(
            "a rethrows function that takes a throwing autoclosure",
            "func run(_ work: () throws -> Void, _ value: @autoclosure () throws -> Int) rethrows",
            "'run' takes an autoclosure; write its double by hand",
            column: 48
        ),
        refusedRequirement(
            "a rethrows operator",
            "static func <~ (_ lhs: Int, _ rhs: () throws -> Void) rethrows",
            "'<~' is an operator; write its double by hand",
            column: 24
        ),
        refusedRequirement(
            "an operator that doesn't throw",
            "static func <~ (_ lhs: Int, _ rhs: Int) -> Int",
            "'<~' is an operator; write its double by hand",
            column: 24
        ),
        refusedRequirement(
            "a rethrows function whose only throwing closure is inout",
            "func run(_ body: inout () throws -> Void) rethrows",
            "'run' takes an inout parameter; write its double by hand",
            column: 21
        ),
        refusedRequirement(
            "a rethrows function whose only throwing closure is an autoclosure",
            "func run(_ value: @autoclosure () throws -> Int) rethrows",
            "'run' takes an autoclosure; write its double by hand",
            column: 21
        ),
        refusedRequirement(
            "a rethrows closure named like the Swift module in a function that returns a generic parameter",
            "func map<Value>(_ Swift: () throws -> Value) rethrows -> Value",
            "'map' has a parameter named 'Swift', a module its spy uses; rename it",
            column: 30
        ),
        refusedRequirement(
            "a value parameter named like the Swift module in a function that returns a generic parameter",
            "func make<Value>(_ Swift: Int) -> Value",
            "'make' has a parameter named 'Swift', a module its spy uses; rename it",
            column: 31
        ),
        refusedRequirement(
            "a returned generic parameter named like the Swift module",
            "func make<Swift>() -> Swift",
            "'make' has a generic parameter named 'Swift', a module its spy uses; rename it",
            column: 34
        ),
        refusedRequirement(
            "a rethrows function that takes a closure that throws Never and doesn't escape",
            "func run(_ work: () throws -> Void, after finished: () throws(Never) -> Void) rethrows",
            "'run' takes 'finished', a closure its spy can't keep; make it @escaping or write it by hand",
            column: 54
        ),
        refusedRequirement(
            "a typed throws of a type that holds a generic parameter",
            "func load<Failure: Error>(_ failure: Failure.Type) throws(Wrapped<Failure>)",
            "'load' throws its generic parameter 'Failure' inside another type; write its double by hand",
            column: 70
        ),
        refusedRequirement(
            "a typed throws of a type that holds a backticked generic parameter",
            "func load<Failure: Error>(_ failure: Failure.Type) throws(Wrapped<`Failure`>)",
            "'load' throws its generic parameter '`Failure`' inside another type; write its double by hand",
            column: 70
        ),
        refusedRequirement(
            "a parameter named like the generic error type it throws",
            "func load<Failure: Error>(_ Failure: Int, as kind: Failure.Type) throws(Failure)",
            "'load' has a parameter named 'Failure', like the error type it throws; rename it",
            column: 40
        ),
        refusedRequirement(
            "a backticked parameter named like the generic error type it throws",
            "func load<Failure: Error>(_ `Failure`: Int, as kind: Failure.Type) throws(Failure)",
            "'load' has a parameter named 'Failure', like the error type it throws; rename it",
            column: 40
        ),
        refusedRequirement(
            "a parameter labeled and named like the generic error type it throws",
            "func load<Failure: Error>(Failure: Int, as kind: Failure.Type) throws(Failure)",
            "'load' has a parameter named 'Failure', like the error type it throws; rename it",
            column: 38
        ),
        refusedRequirement(
            "a parameter with a label and named like the generic error type it throws",
            "func load<Failure: Error>(as Failure: Int, kind: Failure.Type) throws(Failure)",
            "'load' has a parameter named 'Failure', like the error type it throws; rename it",
            column: 41
        ),
        refusedRequirement(
            "a thrown generic parameter named like the Swift module",
            "func load<Swift: Error>(as kind: Swift.Type) throws(Swift)",
            "'load' has a generic parameter named 'Swift', a module its spy uses; rename it",
            column: 64
        ),
        refusedRequirement(
            "another generic parameter named like the Swift module next to a thrown generic",
            "func load<Swift, Failure: Error>(_ value: Swift, as kind: Failure.Type) throws(Failure)",
            "'load' has a generic parameter named 'Swift', a module its spy uses; rename it",
            column: 91
        ),
        refusedRequirement(
            "a parameter named like the Swift module next to a typed throws",
            "func load(_ Swift: Int) throws(LoadError)",
            "'load' has a parameter named 'Swift', a module its spy uses; rename it",
            column: 24
        ),
        Refused(
            name: "a subscript index named like the Swift module next to a typed throws",
            source: "@GenerateSpies\nprotocol Vault {\n"
                + "    subscript(Swift: Int) -> String { get throws(LoadError) }\n}",
            message: "'subscript' has a parameter named 'Swift', a module its spy uses; rename it",
            line: 3,
            column: 15
        ),
        Refused(
            name: "an init parameter named like the Swift module next to a typed throws",
            source: "@GenerateSpies\nprotocol Session {\n    init(Swift: String) throws(LoadError)\n}",
            message: "'init(Swift:)' has a parameter named 'Swift', a module its spy uses; rename it",
            line: 3,
            column: 10
        ),
        refusedRequirement(
            "a thrown generic whose constraint names another generic parameter",
            "func load<Value, Failure: Wrapped<Value>>(_ failure: Failure.Type) throws(Failure)",
            "'load' constrains 'Failure' with its generic parameter 'Value'; write its double by hand",
            column: 46
        ),
        refusedRequirement(
            "a thrown generic whose constraint names another backticked generic parameter",
            "func load<Value, Failure: Wrapped<`Value`>>(_ failure: Failure.Type) throws(Failure)",
            "'load' constrains 'Failure' with its generic parameter '`Value`'; write its double by hand",
            column: 46
        ),
        refusedRequirement(
            "a thrown generic named like the error its spy catches",
            "func load<understudyCaughtError: Error>(_ kind: understudyCaughtError.Type) throws(understudyCaughtError)",
            "'load' throws a type that names 'understudyCaughtError', a name its spy uses; rename it",
            column: 95
        ),
        refusedRequirement(
            "a typed throws of a type inside one named like the error its spy catches",
            "func load() throws(understudyCaughtError.Failure)",
            "'load' throws a type that names 'understudyCaughtError', a name its spy uses; rename it",
            column: 31
        ),
        refusedRequirement(
            "a typed throws of a type holding one named like the error its spy catches",
            "func load() throws(Wrapped<understudyCaughtError>)",
            "'load' throws a type that names 'understudyCaughtError', a name its spy uses; rename it",
            column: 39
        ),
        refusedRequirement(
            "a typed throws of a backticked type named like the error its spy catches",
            "func load() throws(`understudyCaughtError`)",
            "'load' throws a type that names 'understudyCaughtError', a name its spy uses; rename it",
            column: 31
        ),
        refusedRequirement(
            "a typed throws of a type holding a dictionary key named like the error its spy catches",
            "func load() throws(Tally<[understudyCaughtError: Int]>)",
            "'load' throws a type that names 'understudyCaughtError', a name its spy uses; rename it",
            column: 38
        ),
        Refused(
            name: "a subscript whose get throws a type named like the error its spy catches",
            source: "@GenerateSpies\nprotocol Vault {\n"
                + "    subscript(slot: Int) -> String { get throws(understudyCaughtError) }\n}",
            message: "'subscript' throws a type that names 'understudyCaughtError', a name its spy uses; rename it",
            line: 3,
            column: 49
        ),
        Refused(
            name: "an init that throws a type named like the error its spy catches",
            source: "@GenerateSpies\nprotocol Session {\n    init(user: String) throws(understudyCaughtError)\n}",
            message: "'init(user:)' throws a type that names 'understudyCaughtError', a name its spy uses; rename it",
            line: 3,
            column: 31
        ),
        refusedRequirement(
            "a constraint on a recorded generic that names another backticked generic parameter",
            "func keep<Value, Item: Wrapped<`Value`>>(_ value: Value, _ item: Item)",
            "'keep' constrains 'Item' with its generic parameter '`Value`'; write its double by hand",
            column: 43
        ),
        refusedRequirement(
            "a constraint on a returned generic that names another generic parameter",
            "func make<Value, Item: Wrapped<Value>>(_ value: Value) -> Item",
            "'make' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 43
        ),
        refusedRequirement(
            "a class's returned set of a generic whose constraint names another generic parameter",
            "func collect<Value, Items: Sequence<Value> & Hashable>(_ value: Value) -> Set<Items>",
            "'collect' constrains 'Items' with its generic parameter 'Value'; write its double by hand",
            column: 48
        ),
    ]
}

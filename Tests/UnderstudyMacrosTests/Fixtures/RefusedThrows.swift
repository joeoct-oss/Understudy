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
    ]
}

//
//  RefusedArguments.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The ways of taking an argument the macros refuse, each at the parameter, or at the name that
/// keeps the spy from writing it back.
extension ExpansionTests {
    /// Each refused `inout`, `borrowing` or `consuming` parameter, with the message the macros give
    /// and the column it points to.
    static let refusedArguments: [Refused] = [
        refusedRequirement(
            "an inout parameter of a type with no name",
            "func bump(_ value: inout some Numeric)",
            "'bump' takes an inout 'some' parameter, whose type has no name for its spy to write it back as; "
                + "give it a generic parameter instead, such as <Value: Equatable>(_: inout Value)",
            column: 22
        ),
        refusedRequirement(
            "an inout generic whose constraint names another generic parameter",
            "func refill<Value, Item: Wrapped<Value>>(_ items: inout Set<Item>, with value: Value)",
            "'refill' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 45
        ),
        refusedRequirement(
            "an inout generic parameter next to a parameter named like the Swift module",
            "func swap<Value>(_ value: inout Value, _ Swift: Int)",
            "'swap' has a parameter named 'Swift', a module its spy uses; rename it",
            column: 53
        ),
        refusedRequirement(
            "a generic parameter named like the Swift module, taken inout",
            "func swap<Swift>(_ value: inout Swift)",
            "'swap' has a generic parameter named 'Swift', a module its spy uses; rename it",
            column: 17
        ),
        refusedRequirement(
            "a borrowing parameter",
            "func scan(_ value: borrowing Int)",
            "'scan' takes a borrowing parameter; write its double by hand",
            column: 22
        ),
        refusedRequirement(
            "a consuming parameter",
            "func take(_ value: consuming Int)",
            "'take' takes a consuming parameter; write its double by hand",
            column: 22
        ),
    ]
}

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
    /// Each refused `inout`, `borrowing`, `consuming`, `@autoclosure` or `Result` parameter, with
    /// the message the macros give and the column it points to.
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
        refusedRequirement(
            "an autoclosure whose type is a name",
            "func log(_ text: @autoclosure Message)",
            "'log' takes an autoclosure whose type is a name; write the type out or write it by hand",
            column: 21
        ),
        refusedRequirement(
            "a throwing autoclosure in a function that doesn't throw",
            "func log(_ text: @autoclosure () throws -> String)",
            "'log' takes an autoclosure that throws an error it can't throw itself, so its spy "
                + "can't pass that error on; write its double by hand",
            column: 21
        ),
        refusedRequirement(
            "a throwing autoclosure in a function that throws Never",
            "func log(_ text: @autoclosure () throws -> String) throws(Never)",
            "'log' takes an autoclosure that throws an error it can't throw itself, so its spy "
                + "can't pass that error on; write its double by hand",
            column: 21
        ),
        refusedRequirement(
            "an autoclosure that throws any error in a function that throws one type",
            "func log(_ text: @autoclosure () throws -> String) throws(LogError)",
            "'log' takes an autoclosure that throws an error it can't throw itself, so its spy "
                + "can't pass that error on; write its double by hand",
            column: 21
        ),
        refusedRequirement(
            "an autoclosure that throws another type than its function",
            "func log(_ text: @autoclosure () throws(TextError) -> String) throws(LogError)",
            "'log' takes an autoclosure that throws an error it can't throw itself, so its spy "
                + "can't pass that error on; write its double by hand",
            column: 21
        ),
        refusedRequirement(
            "an autoclosure that throws another type than the generic one its function names Error",
            "func log<Error: Swift.Error>(_ text: @autoclosure () throws(TextError) -> String, as error: Error.Type) "
                + "throws(Error)",
            "'log' takes an autoclosure that throws an error it can't throw itself, so its spy "
                + "can't pass that error on; write its double by hand",
            column: 41
        ),
        refusedRequirement(
            "an async autoclosure in a function that isn't async",
            "func log(_ text: @autoclosure () async -> String)",
            "'log' takes an async autoclosure and isn't async, so its spy can't evaluate it; "
                + "write its double by hand",
            column: 21
        ),
        refusedRequirement(
            "an autoclosure subscript index",
            "subscript(index: @autoclosure () -> Int) -> Int { @Spied get {} }",
            "'subscript' takes an autoclosure; write its double by hand",
            column: 15,
            marker: ""
        ),
        refusedRequirement(
            "a closure that takes a generic parameter inout",
            "func save<Value>(_ handler: @escaping (inout Value) -> Void)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 50
        ),
        refusedRequirement(
            "a closure that takes a variadic generic parameter",
            "func save<Value>(_ handler: @escaping (Value...) -> Void)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 50
        ),
        refusedRequirement(
            "a closure that takes a closure over a generic parameter",
            "func save<Value>(_ handler: @escaping (() -> Value) -> Void)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 50
        ),
        refusedRequirement(
            "a closure that gives a closure over a generic parameter",
            "func save<Value>(_ handler: @escaping (Int) -> (Value) -> Void)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 50
        ),
        refusedRequirement(
            "a closure that throws a generic parameter",
            "func save<Value: Error>(_ handler: @escaping () throws(Value) -> Value)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 57
        ),
        refusedRequirement(
            "a closure with an attribute its spy can't write",
            "func save<Value>(_ handler: @escaping @isolated(any) (Value) -> Void)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 40
        ),
        refusedRequirement(
            "a closure in parentheses that doesn't escape",
            "func save<Value>(_ handler: ((Value) -> Void))",
            "'save' takes 'handler', a closure its spy can't keep; make it @escaping or write it by hand",
            column: 31
        ),
        refusedRequirement(
            "a closure in parentheses labelled _ that isn't marked @escaping",
            "func save<Value>(_ handler: (_: (Value) -> Void))",
            "'save' takes 'handler', a closure its spy can't keep; make it @escaping or write it by hand",
            column: 31
        ),
        refusedRequirement(
            "a closure in parentheses under an attribute, which Swift doesn't apply to it",
            "func save<Value: Sendable>(_ handler: @escaping @Sendable ((Value) -> Void))",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 50
        ),
        refusedRequirement(
            "an inout closure over a generic parameter",
            "func save<Value>(_ handler: inout (Value) -> Void)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 46
        ),
        refusedRequirement(
            "an answered closure over a generic parameter",
            "func save<Value>() -> (Value) -> Void",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 34
        ),
        refusedRequirement(
            "an answered tuple with a closure over a generic parameter",
            "func save<Value>() -> (done: (Value) -> Void, count: Int)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 34
        ),
        refusedRequirement(
            "an inout tuple with a closure over a generic parameter",
            "func save<Value>(_ steps: inout (done: (Value) -> Void, count: Int))",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 44
        ),
        refusedRequirement(
            "a closure that takes a Result whose error is a generic parameter",
            "func save<Failure: Error>(_ handler: @escaping (Result<Int, Failure>) -> Void)",
            "'save' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 72
        ),
        refusedRequirement(
            "a closure over a generic whose constraint names another generic parameter",
            "func save<Value, Item: Wrapped<Value>>(_ value: Value, _ handler: @escaping (Item) -> Void)",
            "'save' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 43
        ),
        refusedRequirement(
            "a closure over a generic parameter next to a parameter named like the Swift module",
            "func save<Value>(_ handler: @escaping (Value) -> Void, _ Swift: Int)",
            "'save' has a parameter named 'Swift', a module its spy uses; rename it",
            column: 69
        ),
        refusedRequirement(
            "a Result whose error is a generic parameter",
            "func finish<Value, Failure: Error>(_ result: Result<Value, Failure>)",
            "'finish' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 71
        ),
        refusedRequirement(
            "an optional array of Results whose error is a generic parameter",
            "func finish<Failure: Error>(_ results: [Swift.Result<Int, Failure>]?)",
            "'finish' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 70
        ),
        refusedRequirement(
            "an answered Result whose error is a generic parameter",
            "func load<Value, Failure: Error>(as failure: Failure.Type) -> Result<Value, Failure>",
            "'load' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 88
        ),
        refusedRequirement(
            "a tuple with a Result whose error is a generic parameter",
            "func finish<Failure: Error>(_ last: (Result<Int, Failure>, count: Int))",
            "'finish' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 61
        ),
        refusedRequirement(
            "a tuple of a generic whose constraint names another generic parameter",
            "func finish<Value, Item: Wrapped<Value>>(_ last: (value: Value, item: Item))",
            "'finish' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 45
        ),
        refusedRequirement(
            "an answered tuple with a Result whose error is a generic parameter",
            "func load<Failure: Error>(as failure: Failure.Type) -> (Result<Int, Failure>, count: Int)",
            "'load' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 80
        ),
        refusedRequirement(
            "an answered tuple of a generic whose constraint names another generic parameter",
            "func make<Value, Item: Wrapped<Value>>(_ value: Value) -> (value: Value, item: Item)",
            "'make' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 43
        ),
        refusedRequirement(
            "an array of tuples of a generic whose constraint names another generic parameter",
            "func finish<Value, Item: Wrapped<Value>>(_ last: [(value: Value, item: Item)])",
            "'finish' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 45
        ),
        refusedRequirement(
            "an optional tuple of a generic whose constraint names another generic parameter",
            "func finish<Value, Item: Wrapped<Value>>(_ last: (value: Value, item: Item)?)",
            "'finish' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 45
        ),
        refusedRequirement(
            "a dictionary of tuples of a generic whose constraint names another generic parameter",
            "func finish<Value, Item: Wrapped<Value>>(_ last: [String: (value: Value, item: Item)])",
            "'finish' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 45
        ),
        refusedRequirement(
            "a Result of a tuple of a generic whose constraint names another generic parameter",
            "func finish<Value, Item: Wrapped<Value>>(_ last: Result<(value: Value, item: Item), any Error>)",
            "'finish' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 45
        ),
        refusedRequirement(
            "a dictionary of Results whose error is a generic parameter",
            "func finish<Failure: Error>(_ results: [String: Result<Int, Failure>])",
            "'finish' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 72
        ),
        refusedRequirement(
            "a Result inside a Result whose error is a generic parameter",
            "func finish<Failure: Error>(_ result: Result<Result<Int, Failure>, any Error>)",
            "'finish' uses its generic parameter 'Failure' as a Result's error; write its double by hand",
            column: 69
        ),
        refusedRequirement(
            "a set of a container of a generic parameter",
            "func save<Value: Hashable>(_ values: Result<Set<[Value]>, any Error>)",
            "'save' uses 'Value' inside another type; write its double by hand",
            column: 49
        ),
        refusedRequirement(
            "a Result of a type that holds a generic parameter",
            "func finish<Value>(_ result: Result<Page<Value>, any Error>)",
            "'finish' uses 'Value' inside another type; write its double by hand",
            column: 41
        ),
        refusedRequirement(
            "a Result of a generic whose constraint names another generic parameter",
            "func finish<Value, Item: Wrapped<Value>>(_ result: Result<Item, any Error>, with value: Value)",
            "'finish' constrains 'Item' with its generic parameter 'Value'; write its double by hand",
            column: 45
        ),
    ]
}

//
//  CommandOptions.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The options of a command, each written `--name value`.
struct CommandOptions {
    /// Each option's value, by its name.
    let values: [String: String]

    /// The options in `arguments`.
    init(_ arguments: [String]) throws {
        let names = stride(from: 0, to: arguments.count, by: 2)
        let wrong = names.first { index in !arguments[index].hasPrefix("--") || index + 1 == arguments.count }
        if let wrong {
            throw SpiesUsageError(message: "expected '--<option> <value>' at '\(arguments[wrong])'")
        }
        let pairs = names.map { index in (arguments[index], arguments[index + 1]) }
        values = Dictionary(pairs) { _, last in last }
    }

    /// The value of the option `name`.
    func value(_ name: String) throws -> String {
        guard let value = values[name] else {
            throw SpiesUsageError(message: "missing \(name)")
        }
        return value
    }
}

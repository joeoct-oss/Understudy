//
//  SpiesCommand.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import UnderstudySpyWriting

/// One run of `understudy-spies`: `write`, `test-names` or `check`, with its files.
///
/// File lists come in response files, one path a line, so a large module can't overflow the
/// command line.
enum SpiesCommand {
    /// Scans one module and writes its two spy files and its list.
    case write(WriteCommand)
    /// Writes the type names the test target declares, rewriting the file only when they change.
    case testNames(TestNamesCommand)
    /// Checks every module's list together, and writes an empty Swift file so the build always
    /// runs it.
    case check(CheckCommand)

    /// How to call the tool.
    static let usage = """
        usage: understudy-spies write --module <name> --sources <response file> --test-names <file>
                 --public-spies <file> --internal-spies <file> --list <file> [--when <condition>]
               understudy-spies test-names --sources <response file> --output <file>
               understudy-spies check --lists <response file> --output <file>
        """

    /// The command `arguments` name.
    init(_ arguments: [String]) throws {
        guard let name = arguments.first else {
            throw SpiesUsageError(message: "no command")
        }
        self = try Self.command(named: name, options: try CommandOptions(Array(arguments.dropFirst())))
    }

    /// The command `name`, with `options`.
    private static func command(named name: String, options: CommandOptions) throws -> Self {
        switch name {
        case "write":
            return .write(try WriteCommand(options))
        case "test-names":
            return .testNames(try TestNamesCommand(options))
        case "check":
            return .check(try CheckCommand(options))
        default:
            throw SpiesUsageError(message: "unknown command '\(name)'")
        }
    }

    /// Runs the command, writing its files, and gives the problems found.
    func run() throws -> [SpyProblem] {
        switch self {
        case .write(let command):
            return try command.run()
        case .testNames(let command):
            return try command.run()
        case .check(let command):
            return try command.run()
        }
    }
}

/// A call the tool can't run, with what is wrong.
///
/// - `Error`: thrown while reading the arguments.
struct SpiesUsageError: Error {
    /// What is wrong.
    let message: String
}

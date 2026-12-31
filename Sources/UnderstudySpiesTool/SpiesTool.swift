//
//  SpiesTool.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudySpyWriting

/// What `understudy-spies` does, behind its thin entry point: it runs one command, prints the
/// problems it finds, and gives the exit status that stops the build on an error.
public enum SpiesTool {
    /// How to call the tool.
    public static var usage: String {
        SpiesCommand.usage
    }

    /// Runs the command `arguments` name, printing problems and errors with `print`, and gives the
    /// exit status: 0 when nothing went wrong, 1 when the build must stop, 2 for a wrong call.
    public static func run(_ arguments: [String], printing print: (String) -> Void) -> Int32 {
        do {
            let command = try SpiesCommand(arguments)
            let problems = try command.run()
            for problem in problems {
                print(problem.description)
            }
            return problems.contains { problem in problem.severity == .error } ? 1 : 0
        } catch let error as SpiesUsageError {
            print("error: \(error.message)\n\(SpiesCommand.usage)")
            return 2
        } catch let error as UnreadableSource {
            print(error.problem.description)
            return 1
        } catch {
            print("error: \(error)")
            return 1
        }
    }
}

/// Prints the tool's lines to standard output, where the build reads them.
public struct StandardOutput {
    /// An output to the process's standard output.
    public init() { }

    /// Prints `line`.
    public func print(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}

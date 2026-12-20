//
//  UnderstudySpies+Run.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudySpyWriting

extension UnderstudySpies {
    /// Runs the command `arguments` name, printing problems and errors with `print`, and gives the
    /// exit status: 0 when nothing went wrong, 1 when the build must stop, 2 for a wrong call.
    static func run(_ arguments: [String], printing print: (String) -> Void) -> Int32 {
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
        } catch {
            print("error: \(error)")
            return 1
        }
    }
}

/// Prints to standard output, a line at a time, so the build log keeps each line whole.
struct StandardOutput {
    /// Prints `line`.
    func print(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}

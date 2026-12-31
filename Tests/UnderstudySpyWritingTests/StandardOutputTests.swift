//
//  StandardOutputTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySpiesTool

// Exit tests need Swift 6.2 in its own language mode, where a key path is Sendable, and a platform
// that can start a process.
#if swift(>=6.2) && (os(macOS) || os(Linux))
    /// What the build reads from the tool: each line it prints, whole. The test prints in a process
    /// of its own and reads what that process wrote.
    @Suite("The tool's lines reach the process's standard output")
    struct StandardOutputTests {
        /// What the test reads from the other process: what it printed.
        private static let output: [any PartialKeyPath<ExitTest.Result> & Sendable] = [\.standardOutputContent]

        @Test("Each line printed is written to standard output, ended by a line break")
        func linesReachStandardOutput() async {
            let finished = await #expect(processExitsWith: .success, observing: Self.output) {
                let output = StandardOutput()
                output.print("Store.swift:2:10: error: first")
                output.print("Store.swift:4:1: warning: second")
            }

            let printed = String(bytes: finished?.standardOutputContent ?? [], encoding: .utf8) ?? ""
            #expect(printed.contains("Store.swift:2:10: error: first\nStore.swift:4:1: warning: second\n"))
        }
    }
#endif

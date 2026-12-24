//
//  Main.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudySpiesTool

/// `understudy-spies`, the tool `GenerateSpiesPlugin` runs in a test target's build. It writes the
/// spies of the protocols marked `// understudy:spy` in the modules the test target tests, with
/// `UnderstudySpyWriting`. Problems print as `file:line:column: severity: message`, so SwiftPM and
/// Xcode show them at that line; any error stops the build.
@main
enum UnderstudySpies {
    /// Runs the command the arguments name and exits with its status. Only the system starts it,
    /// so the coverage check leaves this file out; `SpiesTool.run(_:printing:)` holds the work.
    static func main() {
        exit(SpiesTool.run(Array(CommandLine.arguments.dropFirst()), printing: StandardOutput().print))
    }
}

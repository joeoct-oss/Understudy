//
//  Exporter.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Tells the person at the terminal how the export goes.
protocol ProgressReport {
    /// Shows `line`.
    func show(_ line: String)
}

/// A tool with a marked protocol of its own.
@main
enum Exporter {
    static func main() {
        print("Exported.")
    }
}

//
//  SpiesTarget.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A target the spy plugin reads: the test target it runs on, or a module that target tests.
public struct SpiesTarget {
    /// The target's name, as messages show it.
    let name: String
    /// The name an import uses: SwiftPM writes `Domain-Core` as `Domain_Core`.
    let moduleName: String
    /// The target's Swift files.
    let swiftFiles: [URL]
    /// The `#if` condition code that imports the target needs, when the test target links it for
    /// some platforms only.
    let condition: String?

    /// What the names of the files written for the target start with: its name as an identifier,
    /// since a target's name in Xcode can hold a space or a `/`, which would put its files outside
    /// the plugin's folder.
    var fileName: String {
        ModuleName.identifier(name)
    }

    /// Whether one of the target's files has a line that is the marker, `// understudy:spy`. A file
    /// that can't be read counts as one without: the compiler reports it.
    public var holdsMarkedProtocol: Bool {
        swiftFiles.contains { file in
            let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            return text.split(whereSeparator: \.isNewline).contains { line in
                line.trimmingCharacters(in: .whitespaces) == "// understudy:spy"
            }
        }
    }

    /// The target `name`, imported as `moduleName` where `condition` holds, with its Swift files.
    public init(name: String, moduleName: String, swiftFiles: [URL], condition: String? = nil) {
        self.name = name
        self.moduleName = moduleName
        self.swiftFiles = swiftFiles
        self.condition = condition
    }

    /// What to do about the marked protocols of this target, an executable one, which `testTarget`
    /// tests.
    public func unreadExecutableWarning(testTarget: String) -> String {
        "GenerateSpiesPlugin: '\(name)' is an executable target, so its protocols marked `// understudy:spy` get no "
            + "spies. Move them to a library target, or remove the marker and write their spies by hand in "
            + "'\(testTarget)'."
    }
}

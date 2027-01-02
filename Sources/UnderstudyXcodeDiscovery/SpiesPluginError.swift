//
//  SpiesPluginError.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Why the plugin can't run on a target, said once, in place of the compiler errors that would
/// follow.
public enum SpiesPluginError: Error, CustomStringConvertible {
    /// The target the plugin runs on doesn't depend on Understudy, which the spies use.
    case missingUnderstudy(target: String)
    /// The target the plugin runs on isn't a Swift target.
    case notSwift(target: String)
    /// A source file's path holds a line break, which the plugin's lists of paths can't hold.
    case lineBreakInPath(String)

    /// The message the build shows.
    public var description: String {
        switch self {
        case .missingUnderstudy(let target):
            Self.missingUnderstudyMessage(target: target)
        case .notSwift(let target):
            "GenerateSpiesPlugin: '\(target)' isn't a Swift target, so it can't hold spies."
        case .lineBreakInPath(let path):
            Self.lineBreakMessage(path: path)
        }
    }

    /// What to rename when `path` holds a line break.
    private static func lineBreakMessage(path: String) -> String {
        "GenerateSpiesPlugin: the path \(path.debugDescription) has a line break, which the plugin's lists "
            + "of files can't hold. Rename the file or folder."
    }

    /// What to add when `target` doesn't depend on Understudy.
    private static func missingUnderstudyMessage(target: String) -> String {
        "GenerateSpiesPlugin: '\(target)' runs the spy plugin but doesn't depend on Understudy, which the spies it "
            + "writes use. Add .product(name: \"Understudy\", package: \"Understudy\") to its dependencies."
    }
}

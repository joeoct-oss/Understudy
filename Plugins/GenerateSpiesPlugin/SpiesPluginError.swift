//
//  SpiesPluginError.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Why the plugin can't run on a target, said once, in place of the compiler errors that would
/// follow.
enum SpiesPluginError: Error, CustomStringConvertible {
    /// The target the plugin runs on doesn't depend on Understudy, which the spies use.
    case missingUnderstudy(target: String)
    /// The target the plugin runs on isn't a Swift target.
    case notSwift(target: String)

    var description: String {
        switch self {
        case .missingUnderstudy(let target):
            Self.missingUnderstudyMessage(target: target)
        case .notSwift(let target):
            "GenerateSpiesPlugin: '\(target)' isn't a Swift target, so it can't hold spies."
        }
    }

    /// What to add when `target` doesn't depend on Understudy.
    private static func missingUnderstudyMessage(target: String) -> String {
        "GenerateSpiesPlugin: '\(target)' runs the spy plugin but doesn't depend on Understudy, which the spies it "
            + "writes use. Add .product(name: \"Understudy\", package: \"Understudy\") to its dependencies."
    }
}

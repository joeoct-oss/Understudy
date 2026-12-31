//
//  XcodeDiscoveryError.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// Why the modules a test target in an Xcode project tests can't be found, said with what to do.
///
/// - `Error`: thrown to stop the build with one message.
/// - `CustomStringConvertible`: Xcode shows the description.
enum XcodeDiscoveryError: Error, CustomStringConvertible {
    /// The project file isn't there, or isn't one this can read.
    case unreadableProject(URL)
    /// The project file has no target of this name.
    case unknownTarget(String)
    /// The test target links no Understudy, which the spies use.
    case missingUnderstudy(target: String)
    /// The list file can't be read, for the system's `reason`.
    case unreadableListFile(URL, reason: String)
    /// The list file isn't UTF-8.
    case listFileNotUTF8(URL)
    /// A line of the list file isn't a module's name and a folder.
    case unreadableLine(place: String)
    /// A line of the list file starts with a name no import can use.
    case notAModuleName(place: String, name: String)
    /// A line of the list file names a folder with no Swift file.
    case noSwiftFiles(place: String, module: String, folder: URL)

    /// What to write in the list file when the project file leads nowhere.
    private static let listFileAdvice =
        "List the modules to read in \(ListedModules.fileName) in the test target's folder, one a line, such as "
        + "'Domain ../Packages/Domain/Sources/Domain'."

    var description: String {
        switch self {
        case .unreadableProject(let file):
            "GenerateSpiesPlugin: can't read \(file.path). \(Self.listFileAdvice)"
        case .unknownTarget(let target):
            Self.unknownTargetMessage(target: target)
        case .missingUnderstudy(let target):
            Self.missingUnderstudyMessage(target: target)
        case .unreadableListFile(let file, let reason):
            "\(file.path):1: GenerateSpiesPlugin: can't read this file. \(reason)"
        case .listFileNotUTF8(let file):
            "\(file.path):1: GenerateSpiesPlugin: can't read this file as UTF-8. Save the file as UTF-8."
        case .unreadableLine(let place):
            Self.unreadableLineMessage(place: place)
        case .notAModuleName(let place, let name):
            Self.notAModuleNameMessage(place: place, name: name)
        case .noSwiftFiles(let place, let module, let folder):
            "\(place): GenerateSpiesPlugin: no Swift file for '\(module)' in \(folder.path)."
        }
    }

    /// What to do when the project file doesn't hold `target`, which Xcode builds.
    private static func unknownTargetMessage(target: String) -> String {
        "GenerateSpiesPlugin: the project file has no target '\(target)'. If you just added or renamed it, save the "
            + "project and build again."
    }

    /// What a line of the list file, at `place`, must hold.
    private static func unreadableLineMessage(place: String) -> String {
        "\(place): GenerateSpiesPlugin: expected a module and the folder of its Swift files, such as "
            + "'Domain ../Packages/Domain/Sources/Domain'."
    }

    /// The name to write at `place` in place of `name`, as Xcode names the module of such a target.
    private static func notAModuleNameMessage(place: String, name: String) -> String {
        "\(place): GenerateSpiesPlugin: '\(name)' isn't a module name. Write the name an import uses, "
            + "'\(ModuleName.identifier(name))'."
    }

    /// What to add when `target` links no Understudy.
    private static func missingUnderstudyMessage(target: String) -> String {
        "GenerateSpiesPlugin: '\(target)' runs the spy plugin but doesn't link Understudy, which the spies it writes "
            + "use. Add the Understudy product to it under Build Phases, Link Binary With Libraries."
    }
}

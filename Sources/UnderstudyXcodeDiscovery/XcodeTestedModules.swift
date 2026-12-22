//
//  XcodeTestedModules.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The modules a test target in an Xcode project tests, with their Swift files. Xcode tells a build
/// plugin the files of each target but never what a target depends on, so that is read from the
/// project file:
/// - the project's own targets the test target links or depends on, the app it runs in included;
/// - the products it links from packages on this machine, found from each package's manifest;
/// - the modules an `understudy-spies.txt` file in the test target's folder names, which replace a
///   module found another way.
///
/// Remote packages are left out. This is code of `GenerateSpiesPlugin`: a plugin can't link a
/// library, so it compiles these files itself through a linked folder, and the package's tests
/// reach them as a library.
public struct XcodeTestedModules {
    /// A module, by the name it is imported by.
    public struct Module {
        /// The module's name.
        public let name: String
        /// The module's Swift files.
        public let swiftFiles: [URL]
    }

    /// The modules, each name once.
    public let modules: [Module]
    /// What couldn't be found, each with the line to add to the list file.
    public let warnings: [String]

    /// The modules `testTarget` tests in `project`, an `.xcodeproj` folder. `swiftFiles` holds each
    /// of the project's targets' Swift files, by the target's name.
    ///
    /// Throws when the project file has no such target, when the test target links no Understudy,
    /// when a line of the list file is wrong, or when the project file can't be read and there is
    /// no list file to take its place.
    public init(of testTarget: String, in project: URL, swiftFiles: [String: [URL]]) throws {
        let projectFolder = project.standardizedFileURL.deletingLastPathComponent()
        let listed = try ListedModules(forTestFiles: swiftFiles[testTarget] ?? [], in: projectFolder)
        let listedModules = listed?.modules ?? []
        let found: ProjectModules
        do {
            found = try ProjectModules(of: testTarget, in: project, swiftFiles: swiftFiles)
        } catch XcodeDiscoveryError.unreadableProject(let file) {
            guard listed != nil else {
                throw XcodeDiscoveryError.unreadableProject(file)
            }
            modules = Self.unique(listedModules.map(\.module))
            warnings = []
            return
        }
        let kept = found.modules.filter { module in
            !listedModules.contains { listed in listed.replaces(module) }
        }
        modules = Self.unique(kept + listedModules.map(\.module))
        warnings = found.missing
            .filter { module in !listedModules.contains { listed in listed.covers(module) } }
            .map { module in Self.warning(module: module.name, testTarget: testTarget) }
    }

    /// `modules` with the first of each name.
    private static func unique(_ modules: [Module]) -> [Module] {
        modules.reduce(into: [Module]()) { all, module in
            if !all.contains(where: { earlier in earlier.name == module.name }) {
                all.append(module)
            }
        }
    }

    /// What to add to the list file for `module`, whose sources can't be found.
    private static func warning(module: String, testTarget: String) -> String {
        "GenerateSpiesPlugin: can't find the Swift files of '\(module)', which '\(testTarget)' links, so its marked "
            + "protocols get no spies. Add a line with its module and their folder to \(ListedModules.fileName) in "
            + "the test target's folder, such as '\(module) ../Packages/\(module)/Sources/\(module)'."
    }
}

extension ListedModules.Listed {
    /// Whether the line takes the place of `other`, a module found another way: it has the same
    /// name, or its folder holds all of that module's files, so a wrong name can be put right.
    func replaces(_ other: XcodeTestedModules.Module) -> Bool {
        let inside = other.swiftFiles.allSatisfy { file in file.isInside(folder) }
        return module.name == other.name || (inside && !other.swiftFiles.isEmpty)
    }

    /// Whether the line answers for `missing`: it has the module's name. When the package hides
    /// which modules the product holds, any folder in the package answers, since nothing but the
    /// person who wrote the line knows their names.
    func covers(_ missing: ProjectModules.MissingModule) -> Bool {
        let inPackage = missing.packageFolder.map(folder.isInside) ?? false
        return module.name == missing.name || inPackage
    }
}

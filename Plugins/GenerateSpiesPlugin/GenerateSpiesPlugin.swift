//
//  GenerateSpiesPlugin.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import PackagePlugin

/// Writes, into the test target it runs on, the spies of the protocols marked `// understudy:spy`
/// in the modules that target tests, so those modules never depend on Understudy.
///
/// It adds one `write` command for each module the test target tests, one `test-names` command
/// over the test target's files, and one `check` command over every module's list. Each command
/// names the files it reads, so the build reruns only the commands whose files changed.
///
/// In a package, those modules are the ones the test target depends on directly, from its own
/// package or a local one. `GenerateSpiesPlugin+Xcode.swift` has the form for an Xcode project.
@main
struct GenerateSpiesPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: any Target) throws -> [Command] {
        guard let testTarget = target as? SwiftSourceModuleTarget else {
            throw SpiesPluginError.notSwift(target: target.name)
        }
        guard testTarget.dependsOnUnderstudy(in: context.package) else {
            throw SpiesPluginError.missingUnderstudy(target: testTarget.name)
        }
        let tested = TestedModules(of: testTarget, in: context.package)
        for executable in tested.executables where executable.holdsMarkedProtocol {
            Diagnostics.warning(executable.unreadExecutableWarning(testTarget: testTarget.name))
        }
        let modules = tested.modules
        guard !modules.isEmpty else {
            return []
        }
        let plan = SpiesBuildPlan(
            tool: try context.tool(named: "understudy-spies").url,
            workDirectory: context.pluginWorkDirectoryURL
        )
        // The files the test target's other build plugins write count as its own.
        let pluginFiles = testTarget.pluginGeneratedSources.filter { source in source.pathExtension == "swift" }
        return try plan.commands(
            testTarget: testTarget.read(adding: pluginFiles),
            modules: modules.map { module in module.read() }
        )
    }
}

extension SwiftSourceModuleTarget {
    /// Whether one of the target's files has a line that is the marker, `// understudy:spy`. A file
    /// that can't be read counts as one without: the compiler reports it.
    fileprivate var holdsMarkedProtocol: Bool {
        sourceFiles(withSuffix: "swift").contains { file in
            let text = (try? String(contentsOf: file.url, encoding: .utf8)) ?? ""
            return text.split(whereSeparator: \.isNewline).contains { line in
                line.trimmingCharacters(in: .whitespaces) == "// understudy:spy"
            }
        }
    }

    /// What to do about the marked protocols of this executable target, which `testTarget` tests.
    fileprivate func unreadExecutableWarning(testTarget: String) -> String {
        "GenerateSpiesPlugin: '\(name)' is an executable target, so its protocols marked `// understudy:spy` get no "
            + "spies. Move them to a library target, or remove the marker and write their spies by hand in "
            + "'\(testTarget)'."
    }

    /// The target as the plan reads it, with `files` besides its own Swift files.
    fileprivate func read(adding files: [URL] = []) -> SpiesTarget {
        SpiesTarget(
            name: name,
            moduleName: moduleName,
            swiftFiles: sourceFiles(withSuffix: "swift").map(\.url) + files,
            // SwiftPM hides a dependency from the plugin where its condition doesn't hold.
            condition: nil
        )
    }
}

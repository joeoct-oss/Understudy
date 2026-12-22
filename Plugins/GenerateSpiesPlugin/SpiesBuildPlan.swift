//
//  SpiesBuildPlan.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import PackagePlugin

/// The build commands that write a test target's spies, and the files they pass each other.
struct SpiesBuildPlan {
    /// The `understudy-spies` tool.
    let tool: URL
    /// The plugin's own folder for this test target, where every file it writes goes.
    let workDirectory: URL

    /// The commands for `testTarget`, which tests `modules`.
    func commands(testTarget: SwiftSourceModuleTarget, modules: [SwiftSourceModuleTarget]) throws -> [Command] {
        let testNames = file("\(testTarget.name)+UnderstudyTypeNames.generated.swift")
        let lists = modules.map { module in file("\(module.name)+UnderstudySpyList.generated.swift") }
        let writes = try zip(modules, lists).map { module, list in
            try writeCommand(for: module, testNames: testNames, list: list)
        }
        return [try testNamesCommand(for: testTarget, output: testNames)] + writes + [try checkCommand(lists: lists)]
    }

    /// Lists the type names the test target declares, those another build plugin writes in it
    /// included. The spies this plugin writes are left out, or a second build would count them as
    /// the test target's own and write none.
    private func testNamesCommand(for testTarget: SwiftSourceModuleTarget, output: URL) throws -> Command {
        let ownFolder = workDirectory.filePath
        let ownOutputs = ownFolder.hasSuffix("/") ? ownFolder : ownFolder + "/"
        let pluginFiles = testTarget.pluginSwiftFiles.filter { pluginFile in
            !pluginFile.filePath.hasPrefix(ownOutputs)
        }
        let files = testTarget.swiftFiles + pluginFiles
        let sources = try ListFile.write(files, to: file("\(testTarget.name).sources"))
        return .buildCommand(
            displayName: "Listing the types \(testTarget.name) declares",
            executable: tool,
            arguments: ["test-names", "--sources", sources.filePath, "--output", output.filePath],
            inputFiles: files + [sources],
            outputFiles: [output]
        )
    }

    /// Writes one module's spies and its list.
    private func writeCommand(for module: SwiftSourceModuleTarget, testNames: URL, list: URL) throws -> Command {
        let files = module.swiftFiles
        let sources = try ListFile.write(files, to: file("\(module.name).sources"))
        let publicSpies = file("\(module.name)+UnderstudySpies.generated.swift")
        let internalSpies = file("\(module.name)+UnderstudyInternalSpies.generated.swift")
        let options = [
            // The name an import uses: SwiftPM writes `Domain-Core` as `Domain_Core`.
            ("--module", module.moduleName),
            ("--sources", sources.filePath),
            ("--test-names", testNames.filePath),
            ("--public-spies", publicSpies.filePath),
            ("--internal-spies", internalSpies.filePath),
            ("--list", list.filePath),
        ]
        return .buildCommand(
            displayName: "Writing the spies of \(module.name)",
            executable: tool,
            arguments: ["write"] + options.flatMap { option, value in [option, value] },
            inputFiles: files + [sources, testNames],
            outputFiles: [publicSpies, internalSpies, list]
        )
    }

    /// Checks every module's list together.
    private func checkCommand(lists: [URL]) throws -> Command {
        let listFile = try ListFile.write(lists, to: file("UnderstudySpies+Check.lists"))
        let output = file("UnderstudySpies+Check.generated.swift")
        return .buildCommand(
            displayName: "Checking the spies across modules",
            executable: tool,
            arguments: ["check", "--lists", listFile.filePath, "--output", output.filePath],
            inputFiles: lists + [listFile],
            outputFiles: [output]
        )
    }

    /// The file `name` in the plugin's folder.
    private func file(_ name: String) -> URL {
        workDirectory.appending(path: name)
    }
}

extension SwiftSourceModuleTarget {
    /// The target's Swift files.
    var swiftFiles: [URL] {
        sourceFiles(withSuffix: "swift").map(\.url)
    }

    /// The Swift files the target's other build plugins write.
    var pluginSwiftFiles: [URL] {
        pluginGeneratedSources.filter { source in source.pathExtension == "swift" }
    }
}

extension URL {
    /// The file's path as the tool reads it, with no percent encoding.
    var filePath: String {
        path(percentEncoded: false)
    }
}

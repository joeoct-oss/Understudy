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
    /// The files the commands write.
    let written: WrittenFiles

    /// The commands that run `tool` and write in `workDirectory`, the plugin's own folder for the
    /// test target.
    init(tool: URL, workDirectory: URL) {
        self.tool = tool
        written = WrittenFiles(in: workDirectory)
    }

    /// The commands for `testTarget`, which tests `modules`.
    func commands(testTarget: SpiesTarget, modules: [SpiesTarget]) throws -> [Command] {
        let testNames = written.typeNames(of: testTarget)
        let writes = try modules.map { module in try writeCommand(for: module, testNames: testNames) }
        let check = try checkCommand(lists: modules.map { module in written.files(of: module).spyList })
        return [try testNamesCommand(for: testTarget, output: testNames)] + writes + [check]
    }

    /// Lists the type names the test target declares.
    private func testNamesCommand(for testTarget: SpiesTarget, output: URL) throws -> Command {
        let files = written.ownFiles(of: testTarget)
        let sources = try ListFile.write(files, to: written.typeNameSources(of: testTarget))
        return .buildCommand(
            displayName: "Listing the types \(testTarget.name) declares",
            executable: tool,
            arguments: ["test-names", "--sources", sources.filePath, "--output", output.filePath],
            inputFiles: files + [sources],
            outputFiles: [output]
        )
    }

    /// Writes one module's spies and its list.
    private func writeCommand(for module: SpiesTarget, testNames: URL) throws -> Command {
        let files = written.files(of: module)
        let sources = try ListFile.write(module.swiftFiles, to: files.sources)
        let condition = module.condition.map { condition in [("--when", condition)] } ?? []
        let options =
            [
                ("--module", module.moduleName),
                ("--sources", sources.filePath),
                ("--test-names", testNames.filePath),
                ("--public-spies", files.publicSpies.filePath),
                ("--internal-spies", files.internalSpies.filePath),
                ("--list", files.spyList.filePath),
            ] + condition
        return .buildCommand(
            displayName: "Writing the spies of \(module.name)",
            executable: tool,
            arguments: ["write"] + options.flatMap { option, value in [option, value] },
            inputFiles: module.swiftFiles + [sources, testNames],
            outputFiles: [files.publicSpies, files.internalSpies, files.spyList]
        )
    }

    /// Checks every module's list together.
    private func checkCommand(lists: [URL]) throws -> Command {
        let listFile = try ListFile.write(lists, to: written.checkedLists)
        let output = written.check
        return .buildCommand(
            displayName: "Checking the spies across modules",
            executable: tool,
            arguments: ["check", "--lists", listFile.filePath, "--output", output.filePath],
            inputFiles: lists + [listFile],
            outputFiles: [output]
        )
    }
}

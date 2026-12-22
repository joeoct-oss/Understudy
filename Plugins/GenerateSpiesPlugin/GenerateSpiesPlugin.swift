//
//  GenerateSpiesPlugin.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackagePlugin

/// Writes, into the test target it runs on, the spies of the protocols marked `// understudy:spy`
/// in the modules that target tests, so those modules never depend on Understudy.
///
/// It adds one `write` command for each module the test target depends on directly, from its own
/// package or a local one, one `test-names` command over the test target's files, and one `check`
/// command over every module's list. Each command names the files it reads, so the build reruns
/// only the commands whose files changed.
@main
struct GenerateSpiesPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: any Target) throws -> [Command] {
        guard let testTarget = target as? SwiftSourceModuleTarget else {
            throw SpiesPluginError.notSwift(target: target.name)
        }
        guard testTarget.dependsOnUnderstudy(in: context.package) else {
            throw SpiesPluginError.missingUnderstudy(target: testTarget.name)
        }
        let modules = TestedModules(of: testTarget, in: context.package).modules
        guard !modules.isEmpty else {
            return []
        }
        let plan = SpiesBuildPlan(
            tool: try context.tool(named: "understudy-spies").url,
            workDirectory: context.pluginWorkDirectoryURL
        )
        return try plan.commands(testTarget: testTarget, modules: modules)
    }
}

//
//  GenerateSpiesPlugin+Xcode.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(XcodeProjectPlugin)
    import Foundation
    import PackagePlugin
    import XcodeProjectPlugin

    /// The form for a test target in an Xcode project. Xcode gives a plugin each target's files but
    /// not what it depends on, so `XcodeTestedModules` finds the modules it tests.
    ///
    /// - `XcodeBuildToolPlugin`: Xcode runs the plugin on a project's own target through it.
    extension GenerateSpiesPlugin: XcodeBuildToolPlugin {
        func createBuildCommands(context: XcodePluginContext, target: XcodeTarget) throws -> [Command] {
            let files = context.xcodeProject.targets.map { target in (target.displayName, target.swiftFiles) }
            let tested = try XcodeTestedModules(
                of: target.displayName,
                in: context.xcodeProject.file,
                swiftFiles: Dictionary(files) { first, _ in first }
            )
            for warning in tested.warnings {
                Diagnostics.warning(warning)
            }
            guard !tested.modules.isEmpty else {
                return []
            }
            let plan = SpiesBuildPlan(
                tool: try context.tool(named: "understudy-spies").url,
                workDirectory: context.pluginWorkDirectoryURL
            )
            return try plan.commands(
                testTarget: SpiesTarget(
                    name: target.displayName,
                    moduleName: target.displayName,
                    swiftFiles: target.swiftFiles,
                    condition: nil
                ),
                modules: tested.modules.map { module in
                    SpiesTarget(
                        name: module.name,
                        moduleName: module.name,
                        swiftFiles: module.swiftFiles,
                        condition: module.condition
                    )
                }
            )
        }
    }

    extension XcodeProject {
        /// The project's `.xcodeproj` folder.
        fileprivate var file: URL {
            #if compiler(>=6.1)
                let folder = directoryURL
            #else
                // Xcode 16.0 to 16.2 give the folder only as a `Path`.
                let folder = URL(fileURLWithPath: directory.string)
            #endif
            return folder.appending(path: "\(displayName).xcodeproj")
        }
    }

    extension XcodeTarget {
        /// The Swift files the target compiles. One it only copies into its bundle is a resource.
        fileprivate var swiftFiles: [URL] {
            inputFiles.filter { file in file.type == .source }
                .map(\.url)
                .filter { file in file.pathExtension == "swift" }
        }
    }
#endif

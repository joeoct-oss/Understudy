//
//  WriteStoreSpy.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import PackagePlugin

/// Writes `StoreSpy.swift` in the test target by copying `StoreSpy.swift.txt`, as a plugin that
/// writes its own spies would.
@main struct WriteStoreSpy: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: any Target) throws -> [Command] {
        let template = context.package.directoryURL.appending(path: "Plugins/WriteStoreSpy/StoreSpy.swift.txt")
        let output = context.pluginWorkDirectoryURL.appending(path: "StoreSpy.swift")
        return [
            .buildCommand(
                displayName: "Writing StoreSpy",
                executable: URL(filePath: "/bin/cp"),
                arguments: [template.path(percentEncoded: false), output.path(percentEncoded: false)],
                inputFiles: [template],
                outputFiles: [output]
            )
        ]
    }
}

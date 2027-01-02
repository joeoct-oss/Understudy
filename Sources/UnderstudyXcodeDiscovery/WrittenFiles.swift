//
//  WrittenFiles.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The files the spy plugin writes for one test target, by what each holds, all in the plugin's own
/// folder for it.
public struct WrittenFiles {
    /// The files of one module the test target tests.
    public struct Module {
        /// The list of the module's Swift files.
        public let sources: URL
        /// The spies of its public protocols.
        public let publicSpies: URL
        /// The spies of its other protocols.
        public let internalSpies: URL
        /// Its marked protocols, for the check across modules.
        public let spyList: URL
    }

    /// The plugin's own folder for the test target.
    private let folder: URL

    /// The lists the check across modules reads, one path a line.
    public var checkedLists: URL {
        file("UnderstudySpies+Check.lists")
    }

    /// The file the check across modules writes.
    public var check: URL {
        file("UnderstudySpies+Check.generated.swift")
    }

    /// The files in `folder`.
    public init(in folder: URL) {
        self.folder = folder
    }

    /// The files written for `module`.
    public func files(of module: SpiesTarget) -> Module {
        Module(
            sources: file("\(module.fileName)+UnderstudySpies.sources"),
            publicSpies: file("\(module.fileName)+UnderstudySpies.generated.swift"),
            internalSpies: file("\(module.fileName)+UnderstudyInternalSpies.generated.swift"),
            spyList: file("\(module.fileName)+UnderstudySpyList.generated.swift")
        )
    }

    /// The type names `testTarget` declares.
    public func typeNames(of testTarget: SpiesTarget) -> URL {
        file("\(testTarget.fileName)+UnderstudyTypeNames.generated.swift")
    }

    /// The list of the files those type names come from.
    public func typeNameSources(of testTarget: SpiesTarget) -> URL {
        file("\(testTarget.fileName)+UnderstudyTypeNames.sources")
    }

    /// The Swift files `testTarget` holds besides the ones in this folder. The spies the plugin
    /// writes are left out, or a second build would count them as the test target's own and write
    /// none.
    public func ownFiles(of testTarget: SpiesTarget) -> [URL] {
        let path = folder.filePath
        let outputs = path.hasSuffix("/") ? path : path + "/"
        return testTarget.swiftFiles.filter { file in !file.filePath.hasPrefix(outputs) }
    }

    /// The file `name` in the folder.
    private func file(_ name: String) -> URL {
        folder.appending(path: name)
    }
}

extension URL {
    /// The file's path as the tool reads it, with no percent encoding.
    var filePath: String {
        path(percentEncoded: false)
    }
}

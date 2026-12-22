//
//  LocalPackages.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The packages on this machine that a project uses, and where their modules' files are.
struct LocalPackages {
    /// The folder the project file is in, which its paths start from.
    private let projectFolder: URL
    /// The packages whose folder holds a manifest, each once.
    private let packages: [LocalPackage]

    /// The local packages of the project in `projectFolder` whose file holds `objects`: those it
    /// lists as packages, and those that are only a folder in its file list, as Xcode 14 and
    /// earlier add them.
    init(of objects: ProjectObjects, in projectFolder: URL) {
        self.projectFolder = projectFolder
        let listed = objects.localPackagePaths.map { path in projectFolder.folder(at: path) }
        let folders = listed + FileListPaths(objects: objects, projectFolder: projectFolder).folders
        packages =
            folders
            .reduce(into: [URL]()) { found, folder in
                if !found.contains(folder) {
                    found.append(folder)
                }
            }
            .compactMap(LocalPackage.init(at:))
    }

    /// The package `product` comes from: the one the project file names, or else the first that
    /// declares it. None when no package here declares it.
    func package(of product: PackageProduct) -> LocalPackage? {
        guard let path = product.package?.localPackagePath else {
            return packages.first { package in package.manifest.declares(product: product.name) }
        }
        let folder = projectFolder.folder(at: path)
        return packages.first { package in package.folder == folder }
    }
}

/// A package on this machine.
struct LocalPackage {
    /// The modules a product brings.
    struct Contents {
        /// The modules whose files are found.
        let modules: [XcodeTestedModules.Module]
        /// The names of the others.
        let missing: [String]
    }

    /// The package's folder.
    let folder: URL
    /// What its `Package.swift` says.
    let manifest: PackageManifest

    /// Whether this is Understudy, whose own modules hold no marked protocols.
    var isUnderstudy: Bool {
        manifest.targets.contains { target in target.name == "understudy-spies" }
    }

    /// The package in `folder`, or none when it holds no manifest.
    init?(at folder: URL) {
        let file = folder.appendingPathComponent("Package.swift")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return nil
        }
        self.folder = folder
        manifest = PackageManifest(text: text)
    }

    /// Where the files of the target `name` can be, from the package's folder, when its manifest
    /// gives it the path `given`: there, nowhere when it can't be read, or else in the folders
    /// SwiftPM looks in.
    private static func paths(ofTarget name: String, given: ManifestArgument<String>) -> [String] {
        switch given {
        case .value(let path):
            return [path]
        case .unreadable:
            return []
        case .absent:
            return ["Sources", "Source", "src", "srcs"].map { sources in "\(sources)/\(name)" }
        }
    }

    /// The files in `folder` that `target` takes, or none when its manifest doesn't show which.
    private static func files(of target: PackageManifest.Target?, in folder: URL) -> [URL] {
        let sources = target?.sources ?? .absent
        let excluded = target?.excluded ?? .absent
        if sources.isUnreadable || excluded.isUnreadable {
            return []
        }
        let taken = sources.value.map { paths in paths.map(folder.folder(at:)) } ?? [folder]
        let left = (excluded.value ?? []).map(folder.folder(at:))
        return folder.swiftFiles.filter { file in
            taken.contains(where: file.isInside) && !left.contains(where: file.isInside)
        }
    }

    /// The modules `product` brings, or none when the manifest doesn't show its targets.
    func contents(ofProduct product: String) -> Contents? {
        manifest.targets(ofProduct: product).map { targets in
            let names = targets.filter { name in !manifest.namesNoSources(target: name) }
            let modules = names.map(module(named:))
            return Contents(
                modules: modules.filter { module in !module.swiftFiles.isEmpty },
                missing: modules.filter(\.swiftFiles.isEmpty).map(\.name)
            )
        }
    }

    /// The module of the target `name`, with no files when they can't be found.
    private func module(named name: String) -> XcodeTestedModules.Module {
        let target = manifest.target(named: name)
        let files = Self.paths(ofTarget: name, given: target?.path ?? .absent)
            .map { path in Self.files(of: target, in: folder.folder(at: path)) }
            .first { files in !files.isEmpty }
        return XcodeTestedModules.Module(name: ModuleName.identifier(name), swiftFiles: files ?? [])
    }
}

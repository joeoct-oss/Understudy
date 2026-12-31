//
//  ProjectOnDisk.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudyXcodeDiscovery

/// An Xcode project in a folder of its own, removed when the test ends. It starts with one target,
/// `AppTests`, that links the remote Understudy; each test adds what it is about.
final class ProjectOnDisk {
    /// The folder everything is in. The project is in `App/`, so packages can sit beside it.
    let root: URL
    /// The project file's objects, by id. `var` because each test adds its own.
    private var objects: [String: [String: Any]]
    /// The Swift files of each target, as Xcode would give them to a plugin. `var` because each
    /// target added brings its own.
    private(set) var swiftFiles: [String: [URL]]

    /// The project's folder.
    var projectFolder: URL {
        root.appendingPathComponent("App")
    }

    init() throws {
        objects = [:]
        swiftFiles = [:]
        root =
            FileManager.default.temporaryDirectory
            .appendingPathComponent("understudy-project-\(UUID().uuidString)")
            .standardizedFileURL
        objects["project"] = [
            "isa": "PBXProject", "targets": [String](), "packageReferences": ["remote"], "mainGroup": "files",
            "buildConfigurationList": "projectSettings",
        ]
        objects["files"] = ["isa": "PBXGroup", "children": [String](), "sourceTree": "<group>"]
        objects["remote"] = ["isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/Understudy"]
        try addTarget("AppTests", files: ["AppTests/GreeterTests.swift"])
        link("Understudy", to: "AppTests", from: "remote")
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// Adds a target with `files`, written to disk.
    func addTarget(_ name: String, files: [String], settings: [[String: Any]] = [[:]]) throws {
        objects[name] = [
            "isa": "PBXNativeTarget", "name": name, "productReference": "\(name).product",
            "buildPhases": ["\(name).link"], "buildConfigurationList": "\(name).settings",
        ]
        objects["\(name).product"] = ["isa": "PBXFileReference", "sourceTree": "BUILT_PRODUCTS_DIR"]
        objects["\(name).link"] = ["isa": "PBXFrameworksBuildPhase"]
        addSettings(settings, to: "\(name).settings")
        append(name, to: "targets", of: "project")
        swiftFiles[name] = try files.map { file in try write("public protocol Placeholder {}", to: "App/\(file)") }
    }

    /// Adds a target that builds no product, such as one that only runs a script.
    func addProductlessTarget(_ name: String) {
        objects[name] = ["isa": "PBXAggregateTarget", "name": name]
        append(name, to: "targets", of: "project")
    }

    /// Gives the settings list `list` one configuration for each of `settings`, Debug last.
    func addSettings(_ settings: [[String: Any]], to list: String) {
        let names = settings.indices.map { index in index == settings.count - 1 ? "Debug" : "Release\(index)" }
        for (name, values) in zip(names, settings) {
            objects["\(list).\(name)"] = ["isa": "XCBuildConfiguration", "name": name, "buildSettings": values]
        }
        objects[list] = [
            "isa": "XCConfigurationList", "buildConfigurations": names.map { name in "\(list).\(name)" },
        ]
    }

    /// Gives the project's own settings, which every target starts from.
    func setProjectSettings(_ settings: [String: Any]) {
        let configurations = [settings]
        addSettings(configurations, to: "projectSettings")
    }

    /// Links `target`'s product to `other`, with the platform `filter` fields Xcode writes.
    func linkTarget(_ target: String, to other: String, filter: [String: Any] = [:]) {
        let fields: [String: Any] = ["isa": "PBXBuildFile", "fileRef": "\(target).product"]
        objects["\(other).links.\(target)"] = fields.merging(filter) { _, filtered in filtered }
        append("\(other).links.\(target)", to: "files", of: "\(other).link")
    }

    /// Makes `other` depend on `target` without linking it, as a test target does on its app, with
    /// the platform `filter` fields Xcode writes.
    func depend(on target: String, from other: String, filter: [String: Any] = [:]) {
        let fields: [String: Any] = ["isa": "PBXTargetDependency", "target": target]
        objects["\(other).needs.\(target)"] = fields.merging(filter) { _, filtered in filtered }
        append("\(other).needs.\(target)", to: "dependencies", of: other)
    }

    /// Links the package product `product` to `target`, from the package reference `package`.
    func link(_ product: String, to target: String, from package: String? = nil) {
        // `var` because most products name no package.
        var fields: [String: Any] = ["isa": "XCSwiftPackageProductDependency", "productName": product]
        fields["package"] = package
        objects["\(target).product.\(product)"] = fields
        append("\(target).product.\(product)", to: "packageProductDependencies", of: target)
    }

    /// Puts the package product `product`, which `target` already takes, in its link phase with the
    /// platform `filter` fields Xcode writes.
    func filterProduct(_ product: String, of target: String, by filter: [String: Any]) {
        let fields: [String: Any] = ["isa": "PBXBuildFile", "productRef": "\(target).product.\(product)"]
        objects["\(target).links.\(product)"] = fields.merging(filter) { _, filtered in filtered }
        append("\(target).links.\(product)", to: "files", of: "\(target).link")
    }

    /// Takes every package product off `target`.
    func unlinkProducts(from target: String) {
        objects[target]?["packageProductDependencies"] = nil
    }

    /// Lists the local package at `path`, from the project's folder, as Xcode 15 and later do, and
    /// gives its reference.
    @discardableResult
    func addPackageReference(_ path: String) -> String {
        objects["package.\(path)"] = ["isa": "XCLocalSwiftPackageReference", "relativePath": path]
        append("package.\(path)", to: "packageReferences", of: "project")
        return "package.\(path)"
    }

    /// Adds an entry to the file list, in `group`, with the fields a test gives.
    func addFile(_ id: String, in group: String? = "files", _ fields: [String: Any]) {
        objects[id] = fields
        if let group {
            append(id, to: "children", of: group)
        }
    }

    /// Writes a package at `path`, from the root, with `manifest` and one file in each of
    /// `folders`.
    func writePackage(at path: String, manifest: String, sources folders: [String]) throws {
        try write("// swift-tools-version: 6.0\nimport PackageDescription\n\(manifest)", to: "\(path)/Package.swift")
        for folder in folders {
            try write("public protocol Placeholder {}", to: "\(path)/\(folder)/Placeholder.swift")
        }
    }

    /// Writes `text` to `path`, from the root.
    @discardableResult
    func write(_ text: String, to path: String) throws -> URL {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// The modules `AppTests` tests, after writing the project file.
    func testedModules() throws -> XcodeTestedModules {
        let contents: [String: Any] = ["objects": objects, "rootObject": "project"]
        let data = try PropertyListSerialization.data(fromPropertyList: contents, format: .xml, options: 0)
        let project = projectFolder.appendingPathComponent("App.xcodeproj")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try data.write(to: project.appendingPathComponent("project.pbxproj"))
        return try XcodeTestedModules(of: "AppTests", in: project, swiftFiles: swiftFiles)
    }

    /// The modules `AppTests` tests, each as `Name: files`, the files from the root.
    func moduleList() throws -> [String] {
        try testedModules().list(from: root)
    }

    /// The message that stops the build, or none when nothing does.
    func failure() -> String? {
        do {
            _ = try testedModules()
            return nil
        } catch {
            return "\(error)".replacingOccurrences(of: root.path, with: "")
        }
    }

    private func append(_ id: String, to field: String, of object: String) {
        let ids = objects[object]?[field] as? [String] ?? []
        objects[object]?[field] = ids + [id]
    }
}

extension XcodeTestedModules {
    /// Each module as `Name: files`, the files from `root`.
    func list(from root: URL) -> [String] {
        modules.map { module in
            let files = module.swiftFiles.map { file in
                file.standardizedFileURL.path.replacingOccurrences(of: root.standardizedFileURL.path + "/", with: "")
            }
            return "\(module.name): \(files.joined(separator: ", "))"
        }
    }
}

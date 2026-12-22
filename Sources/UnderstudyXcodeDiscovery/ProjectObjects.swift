//
//  ProjectObjects.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The objects of an Xcode project file. The file is a property list: one dictionary of objects by
/// id, each with an `isa` that names its kind, which point at each other by id.
struct ProjectObjects {
    /// Every object, by its id.
    private let objects: [String: ProjectObject]
    /// The project itself, the object every other is reached from.
    private let project: ProjectObject

    /// The project's targets.
    var targets: [ProjectObject] {
        all(project.list("targets"))
    }

    /// The local packages the project lists, by the folder each is in, relative to the project's.
    var localPackagePaths: [String] {
        all(project.list("packageReferences")).compactMap { reference in reference.localPackagePath }
    }

    /// The build settings every target starts from.
    var projectSettings: [String: Any] {
        settings(of: project)
    }

    /// Reads the project file inside `project`, an `.xcodeproj` folder.
    init(of project: URL) throws {
        let file = project.appendingPathComponent("project.pbxproj")
        let contents = try? PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        guard
            let plist = contents as? [String: Any],
            let fieldsByID = plist["objects"] as? [String: [String: Any]],
            let root = plist["rootObject"] as? String,
            let rootFields = fieldsByID[root]
        else {
            throw XcodeDiscoveryError.unreadableProject(file)
        }
        objects = fieldsByID.mapValues(ProjectObject.init(fields:))
        self.project = ProjectObject(fields: rootFields)
    }

    /// The object with `id`.
    func object(_ id: String?) -> ProjectObject? {
        id.flatMap { id in objects[id] }
    }

    /// The objects with `ids`, in order, those the file doesn't hold left out.
    func all(_ ids: [String]) -> [ProjectObject] {
        ids.compactMap { id in objects[id] }
    }

    /// Every object of a kind, by its id.
    func objects(ofKind kind: String) -> [String: ProjectObject] {
        objects.filter { _, object in object.kind == kind }
    }

    /// The build settings `owner`, the project or a target, sets itself: its Debug ones, which
    /// tests build with, or its first when none has that name.
    func settings(of owner: ProjectObject) -> [String: Any] {
        let list = object(owner.text("buildConfigurationList"))
        let configurations = all(list?.list("buildConfigurations") ?? [])
        let debug = configurations.first { configuration in configuration.text("name") == "Debug" }
        return (debug ?? configurations.first)?.fields["buildSettings"] as? [String: Any] ?? [:]
    }
}

/// One object of a project file.
struct ProjectObject {
    /// The object's fields, as the property list holds them.
    let fields: [String: Any]

    /// What the object is, such as `PBXNativeTarget`.
    var kind: String? {
        text("isa")
    }

    /// The folder of the local package the object refers to, when it refers to one.
    var localPackagePath: String? {
        kind == "XCLocalSwiftPackageReference" ? text("relativePath") : nil
    }

    /// The text in `field`.
    func text(_ field: String) -> String? {
        fields[field] as? String
    }

    /// The texts in `field`, or none when it isn't a list.
    func list(_ field: String) -> [String] {
        fields[field] as? [String] ?? []
    }
}

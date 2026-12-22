//
//  FileListPaths.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// Where the folders in a project's file list are on disk. Each entry's path starts from the group
/// it is in, or from the project's folder, or from the disk's root, as its `sourceTree` says.
struct FileListPaths {
    /// The project file's objects.
    private let objects: ProjectObjects
    /// The folder the project file is in.
    private let projectFolder: URL
    /// The group each entry is in, by the entry's id.
    private let groups: [String: String]

    /// Every entry that is a folder, in the order of their ids, so two builds read the same list.
    var folders: [URL] {
        let folderKinds = ["wrapper", "folder"]
        let noEntries: Set<String> = []
        return objects.objects(ofKind: "PBXFileReference")
            .filter { _, file in file.text("lastKnownFileType").map(folderKinds.contains) ?? false }
            .sorted { left, right in left.key < right.key }
            .compactMap { id, _ in location(of: id, within: noEntries) }
    }

    /// The paths of the project in `projectFolder` whose file holds `objects`.
    init(objects: ProjectObjects, projectFolder: URL) {
        self.objects = objects
        self.projectFolder = projectFolder
        let pairs = objects.objects(ofKind: "PBXGroup").flatMap { id, group in
            group.list("children").map { child in (child, id) }
        }
        groups = Dictionary(pairs) { first, _ in first }
    }

    /// Where the entry `id` is, or none when it is somewhere only a build knows, such as the
    /// products folder. `visited` holds the entries already followed, so groups that hold each
    /// other end.
    private func location(of id: String, within visited: Set<String>) -> URL? {
        guard let entry = objects.object(id), !visited.contains(id) else {
            return nil
        }
        let path = entry.text("path")
        switch entry.text("sourceTree") {
        case "<group>":
            return groupFolder(of: id, within: visited).map { folder in folder.folder(at: path ?? "") }
        case "SOURCE_ROOT":
            return projectFolder.folder(at: path ?? "")
        case "<absolute>":
            return path.map(projectFolder.folder(at:))
        default:
            return nil
        }
    }

    /// The folder of the group the entry `id` is in. An entry in no group is the main group, which
    /// starts at the project's folder.
    private func groupFolder(of id: String, within visited: Set<String>) -> URL? {
        guard let group = groups[id] else {
            return projectFolder
        }
        return location(of: group, within: visited.union(CollectionOfOne(id)))
    }
}

extension URL {
    /// The Swift files in this folder and the folders in it, hidden ones left out, sorted, so two
    /// builds read the same list. None when there is no folder here.
    var swiftFiles: [URL] {
        let files = FileManager.default.enumerator(
            at: self,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        return (files?.compactMap { file in file as? URL } ?? [])
            .filter { file in file.pathExtension == "swift" }
            .sorted { left, right in left.path < right.path }
    }

    /// Whether this file or folder is `folder` or somewhere in it.
    func isInside(_ folder: URL) -> Bool {
        standardizedFileURL.pathComponents.starts(with: folder.standardizedFileURL.pathComponents)
    }

    /// The folder at `path`, which starts from this folder unless it starts with `/`, with its
    /// `..` resolved, so two ways to write one folder compare as equal.
    func folder(at path: String) -> URL {
        let folder = path.hasPrefix("/") ? URL(fileURLWithPath: path) : appendingPathComponent(path)
        return URL(fileURLWithPath: folder.standardizedFileURL.path, isDirectory: true)
    }
}

//
//  ListedModules.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The modules an `understudy-spies.txt` file names, for those a project file doesn't lead to. Each
/// line is a module's name and the folder of its Swift files, from the list file's own folder, such
/// as `Domain ../Packages/Domain/Sources/Domain`. Blank lines and lines that start with `#` are
/// skipped.
struct ListedModules {
    /// A module a line names.
    struct Listed {
        /// The module, with its files.
        let module: XcodeTestedModules.Module
        /// The folder the line gives.
        let folder: URL
    }

    /// The list file's name.
    static let fileName = "understudy-spies.txt"

    /// The modules, in the file's order. A name on several lines counts on the first one only.
    let modules: [Listed]

    /// The modules the list file of the test target with `testFiles` names, or none when it has no
    /// list file. It is looked for in the folder all the test files share, then in each folder
    /// above, up to `projectFolder`, so one file at the top can serve every test target.
    init?(forTestFiles testFiles: [URL], in projectFolder: URL) throws {
        let folders = Self.folders(from: Self.sharedFolder(of: testFiles) ?? projectFolder, upTo: projectFolder)
        let files = folders.map { folder in folder.appendingPathComponent(Self.fileName) }
        guard let file = files.first(where: { file in FileManager.default.fileExists(atPath: file.path) }) else {
            return nil
        }
        let folder = file.deletingLastPathComponent()
        // Split without dropping empty lines, so a message gives the line's own number.
        modules = try String(contentsOf: file, encoding: .utf8)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .enumerated()
            .map { offset, line in (offset + 1, line.trimmingCharacters(in: .whitespaces)) }
            .filter { _, line in !line.isEmpty && !line.hasPrefix("#") }
            .map { number, line in try Self.listed(line, from: folder, at: "\(file.path):\(number)") }
            .reduce(into: [Listed]()) { listed, line in
                if !listed.contains(where: { earlier in earlier.module.name == line.module.name }) {
                    listed.append(line)
                }
            }
    }

    /// The module `line` names, with its folder read from `folder`. `place` says where the line is.
    private static func listed(_ line: String, from folder: URL, at place: String) throws -> Listed {
        let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 2, let name = parts.first, let path = parts.last else {
            throw XcodeDiscoveryError.unreadableLine(place: place)
        }
        let sources = folder.folder(at: path.trimmingCharacters(in: .whitespaces))
        guard !sources.swiftFiles.isEmpty else {
            throw XcodeDiscoveryError.noSwiftFiles(place: place, module: name, folder: sources)
        }
        return Listed(module: XcodeTestedModules.Module(name: name, swiftFiles: sources.swiftFiles), folder: sources)
    }

    /// The deepest folder that holds every file in `files`.
    private static func sharedFolder(of files: [URL]) -> URL? {
        let folders = files.map { file in file.standardizedFileURL.deletingLastPathComponent().pathComponents }
        guard let first = folders.first else {
            return nil
        }
        let shared = folders.dropFirst().reduce(first) { shared, folder in
            zip(shared, folder).prefix { left, right in left == right }.map { left, _ in left }
        }
        return URL(fileURLWithPath: NSString.path(withComponents: shared), isDirectory: true)
    }

    /// `folder` and each folder above it, up to `top`. Only `folder` when it isn't inside `top`.
    private static func folders(from folder: URL, upTo top: URL) -> [URL] {
        let topCount = top.standardizedFileURL.pathComponents.count
        let depth = folder.pathComponents.count - topCount
        guard depth > 0, folder.pathComponents.starts(with: top.standardizedFileURL.pathComponents) else {
            return [folder]
        }
        return (0...depth).map { steps in
            (0..<steps).reduce(folder) { current, _ in current.deletingLastPathComponent() }
        }
    }
}

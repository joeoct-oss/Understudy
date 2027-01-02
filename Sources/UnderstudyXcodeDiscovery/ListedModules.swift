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

    /// A line that names a module, before its folder is read.
    private struct Line {
        /// The module's name.
        let name: String
        /// Its folder, as the line writes it.
        let path: String
        /// Where the line is, for a message.
        let place: String

        /// The line `text`, found at `place`.
        init(_ text: String, at place: String) throws {
            let parts = text.split(maxSplits: 1, whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count == 2, let name = parts.first, let path = parts.last else {
                throw XcodeDiscoveryError.unreadableLine(place: place)
            }
            // A module's spies import it by this name, so another would fail in every spy file.
            guard name == ModuleName.identifier(name) else {
                throw XcodeDiscoveryError.notAModuleName(place: place, name: name)
            }
            self.name = name
            self.path = path.trimmingCharacters(in: .whitespaces)
            self.place = place
        }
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
        modules = try Self.text(of: file)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .enumerated()
            .map { offset, line in (offset + 1, line.trimmingCharacters(in: .whitespaces)) }
            .filter { _, line in !line.isEmpty && !line.hasPrefix("#") }
            .map { number, line in try Line(line, at: "\(file.path):\(number)") }
            .reduce(into: [Line]()) { lines, line in
                if !lines.contains(where: { earlier in earlier.name == line.name }) {
                    lines.append(line)
                }
            }
            .map { line in try Self.listed(line, from: folder) }
    }

    /// The text of the list file `file`, without the byte order mark some editors start it with.
    private static func text(of file: URL) throws -> String {
        let bytes: Data
        do {
            bytes = try Data(contentsOf: file)
        } catch {
            throw XcodeDiscoveryError.unreadableListFile(file, reason: error.localizedDescription)
        }
        let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]
        let content = bytes.starts(with: byteOrderMark) ? bytes.dropFirst(byteOrderMark.count) : bytes
        guard let text = String(bytes: content, encoding: .utf8) else {
            throw XcodeDiscoveryError.listFileNotUTF8(file)
        }
        return text
    }

    /// The module `line` names, with its folder read from `folder`.
    private static func listed(_ line: Line, from folder: URL) throws -> Listed {
        let sources = folder.folder(at: line.path)
        guard !sources.swiftFiles.isEmpty else {
            throw XcodeDiscoveryError.noSwiftFiles(place: line.place, module: line.name, folder: sources)
        }
        let module = XcodeTestedModules.Module(name: line.name, swiftFiles: sources.swiftFiles, platforms: .every)
        return Listed(module: module, folder: sources)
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

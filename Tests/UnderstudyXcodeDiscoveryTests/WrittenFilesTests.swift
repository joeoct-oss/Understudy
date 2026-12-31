//
//  WrittenFilesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyXcodeDiscovery

/// The files the plugin writes for a test target: where they are, what they are called, and the
/// lists among them.
@Suite("The spy plugin's files stay in its own folder and are written only when they change")
final class WrittenFilesTests {
    /// The plugin's own folder for the test target.
    let folder: URL

    init() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("understudy-plugin-\(UUID().uuidString)")
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test(
        "A target's name with a space or a slash names a file in the plugin's folder",
        arguments: ["App Tests", "App/Tests"]
    )
    func targetNameWithASpaceOrSlashNamesAFileInThePluginsFolder(name: String) {
        let files = [URL]()
        let target = SpiesTarget(name: name, moduleName: name, swiftFiles: files)

        let written = WrittenFiles(in: folder)
        let module = written.files(of: target)

        let urls = [
            written.typeNames(of: target), written.typeNameSources(of: target),
            module.sources, module.publicSpies, module.internalSpies, module.spyList,
        ]
        let expected = [
            "App_Tests+UnderstudyTypeNames.generated.swift", "App_Tests+UnderstudyTypeNames.sources",
            "App_Tests+UnderstudySpies.sources", "App_Tests+UnderstudySpies.generated.swift",
            "App_Tests+UnderstudyInternalSpies.generated.swift", "App_Tests+UnderstudySpyList.generated.swift",
        ]
        #expect(urls.map(\.lastPathComponent) == expected)
        #expect(urls.allSatisfy { url in url.deletingLastPathComponent().path == folder.path })
    }

    @Test("The check across modules has files of its own")
    func checkHasItsOwnFiles() {
        let written = WrittenFiles(in: folder)

        #expect(written.checkedLists.lastPathComponent == "UnderstudySpies+Check.lists")
        #expect(written.check.lastPathComponent == "UnderstudySpies+Check.generated.swift")
    }

    @Test("The test target's own files leave out the plugin's, but not those of a folder with a longer name")
    func writtenSpiesAreNotTheTestTargetsOwn() {
        let test = folder.deletingLastPathComponent().appendingPathComponent("StoreTests.swift")
        let neighbour = URL(fileURLWithPath: folder.path + "-other/StoreSpy.swift")
        let files = [test, folder.appendingPathComponent("Domain+UnderstudySpies.generated.swift"), neighbour]
        let target = SpiesTarget(name: "AppTests", moduleName: "AppTests", swiftFiles: files)
        let folders = [folder, URL(fileURLWithPath: folder.path, isDirectory: true)]
        let expected = [test, neighbour]

        #expect(folders.allSatisfy { folder in WrittenFiles(in: folder).ownFiles(of: target) == expected })
    }

    @Test("A list holds each path on a line, in order, in a folder made for it")
    func listHoldsEachPath() throws {
        let paths = [URL(fileURLWithPath: "/App/My Shop/Cart.swift"), URL(fileURLWithPath: "/App/Café.swift")]
        let file = folder.appendingPathComponent("Shop.sources")

        let given = try ListFile.write(paths, to: file)

        #expect(given == file)
        #expect(try String(contentsOf: file, encoding: .utf8) == "/App/My Shop/Cart.swift\n/App/Café.swift\n")
    }

    @Test("A list with the same paths keeps its date, so the command that reads it doesn't run again")
    func listWithTheSamePathsKeepsItsDate() throws {
        let paths = [URL(fileURLWithPath: "/App/Cart.swift")]
        let morePaths = paths + [URL(fileURLWithPath: "/App/Order.swift")]
        let past: [FileAttributeKey: Any] = [.modificationDate: Date(timeIntervalSince1970: 1_000_000)]
        let file = try ListFile.write(paths, to: folder.appendingPathComponent("Shop.sources"))
        try FileManager.default.setAttributes(past, ofItemAtPath: file.path)
        let longAgo = try date(of: file)

        _ = try ListFile.write(paths, to: file)
        let sameDate = try date(of: file)
        _ = try ListFile.write(morePaths, to: file)
        let newDate = try date(of: file)

        #expect(sameDate == longAgo)
        #expect(newDate > longAgo)
    }

    @Test("A path with a line break is refused, since it would read as two")
    func pathWithALineBreakIsRefused() {
        let paths = [URL(fileURLWithPath: "/App/Cart.swift"), URL(fileURLWithPath: "/App/Or\nder.swift")]

        let writing = Result { try ListFile.write(paths, to: folder.appendingPathComponent("Shop.sources")) }

        let expected =
            "GenerateSpiesPlugin: the path \"/App/Or\\nder.swift\" has a line break, which the plugin's lists of files "
            + "can't hold. Rename the file or folder."
        #expect(throws: SpiesPluginError.self) { try writing.get() }
        guard case .failure(let error) = writing else {
            return
        }
        #expect("\(error)" == expected)
    }

    /// When `file` was last written.
    private func date(of file: URL) throws -> Date {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        return try #require(attributes[.modificationDate] as? Date)
    }
}

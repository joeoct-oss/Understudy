//
//  PlatformOnlyModuleTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudySpiesTool
import UnderstudySpyWriting

/// A module the test target links on some platforms only can't be imported on the others, so
/// everything its written files hold is under the condition the plugin gives.
@Suite("A module linked for some platforms gets its spies on those platforms only")
struct PlatformOnlyModuleTests {
    @Test("Both written files are under the condition whole, the imports included")
    func bothFilesAreUnderTheCondition() {
        let spies = spies(of: "MacKit", from: "// understudy:spy\npublic protocol Menu {}\n")

        let compiled = spies.compiled(when: "os(macOS)")

        #expect(compiled.publicSpies == "#if os(macOS)\n\(spies.publicSpies)\n#endif\n")
        #expect(compiled.internalSpies == "#if os(macOS)\n\(spies.internalSpies)\n#endif\n")
    }

    @Test("A condition of several platforms stays whole beside a protocol's own #if")
    func severalPlatformsStayWhole() {
        let source = "#if DEBUG\n// understudy:spy\npublic protocol Menu {}\n#endif\n"
        let spies = spies(of: "MacKit", from: source)

        let compiled = spies.compiled(when: "os(macOS) || os(tvOS)")

        let expected = [["(os(macOS) || os(tvOS))", "DEBUG"]]
        #expect(compiled.list.marked.map(\.conditions) == expected)
    }

    @Test("A macOS module and an iOS one can mark protocols of the same name")
    func sameNameOnTwoPlatformsIsNoClash() {
        let source = "// understudy:spy\npublic protocol Menu {}\n"
        let mac = spies(of: "MacKit", from: source).compiled(when: "os(macOS)")
        let phone = spies(of: "PhoneKit", from: source).compiled(when: "os(iOS)")
        let lists = [mac.list, phone.list]

        #expect(SpyListCheck.problems(in: lists).isEmpty)
    }

    @Test("A protocol of one macOS module can inherit a marked one of another")
    func parentInAnotherModuleOfThePlatformIsFound() {
        let parent = spies(of: "MacKit", from: "// understudy:spy\npublic protocol Menu {}\n")
        let childSource = "import MacKit\n// understudy:spy\npublic protocol DockMenu: Menu {}\n"
        let child = spies(of: "DockKit", from: childSource)
        let lists = [parent, child].map { spies in spies.compiled(when: "os(macOS)").list }

        #expect(SpyListCheck.problems(in: lists).isEmpty)
    }

    @Test("write --when puts its files under the condition")
    func writeTakesTheCondition() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "understudy-when-\(UUID().uuidString)"
        )
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: folder)
        }
        let path = { (name: String) in folder.appendingPathComponent(name).path }
        try "// understudy:spy\npublic protocol Menu {}\n".write(
            toFile: path("Menu.swift"),
            atomically: true,
            encoding: .utf8
        )
        try "\(path("Menu.swift"))\n".write(toFile: path("Sources.txt"), atomically: true, encoding: .utf8)
        try CommentFile.data(holding: Data()).write(to: folder.appendingPathComponent("Names.swift"))
        let arguments = [
            "write", "--module", "MacKit", "--sources", path("Sources.txt"), "--test-names", path("Names.swift"),
            "--public-spies", path("Public.swift"), "--internal-spies", path("Internal.swift"),
            "--list", path("List.swift"), "--when", "os(macOS)",
        ]

        let status = SpiesTool.run(arguments) { _ in }

        #expect(status == 0)
        let written = try String(contentsOfFile: path("Public.swift"), encoding: .utf8)
        #expect(written.hasPrefix("#if os(macOS)\n"))
        #expect(written.contains("import MacKit"))
        #expect(written.hasSuffix("#endif\n"))
    }

    /// What `module`'s one file, holding `text`, gives.
    private func spies(of module: String, from text: String) -> ModuleSpies {
        let sources = [SpySource(path: "\(module)/Menu.swift", text: text)]
        return SpyScanner.spies(of: module, in: sources)
    }
}

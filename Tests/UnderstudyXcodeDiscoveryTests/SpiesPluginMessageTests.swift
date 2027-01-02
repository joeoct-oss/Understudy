//
//  SpiesPluginMessageTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyXcodeDiscovery

/// What a person reads when the plugin can't write a target's spies, said with what to do.
@Suite("The spy plugin says what is wrong with a target and what to change")
final class SpiesPluginMessageTests {
    /// A folder of its own for each test's files.
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("understudy-marker-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test("A test target with no Understudy is told the dependency to add")
    func missingUnderstudyNamesTheDependency() {
        let expected =
            "GenerateSpiesPlugin: 'AppTests' runs the spy plugin but doesn't depend on Understudy, which the spies it "
            + "writes use. Add .product(name: \"Understudy\", package: \"Understudy\") to its dependencies."
        #expect(SpiesPluginError.missingUnderstudy(target: "AppTests").description == expected)
    }

    @Test("A target of another language is told it can't hold spies")
    func otherLanguageIsNamed() {
        let expected = "GenerateSpiesPlugin: 'Bridge' isn't a Swift target, so it can't hold spies."
        #expect(SpiesPluginError.notSwift(target: "Bridge").description == expected)
    }

    @Test("An executable target's warning names it, and both ways out")
    func executableWarningNamesBothWaysOut() throws {
        let expected =
            "GenerateSpiesPlugin: 'Exporter' is an executable target, so its protocols marked `// understudy:spy` get "
            + "no spies. Move them to a library target, or remove the marker and write their spies by hand in "
            + "'ToolTests'."
        #expect(try target(holding: "").unreadExecutableWarning(testTarget: "ToolTests") == expected)
    }

    @Test(
        "Only a line that is the marker counts as one",
        arguments: [
            ("// understudy:spy\nprotocol Store {}\n", true),
            ("enum Shop {\n    // understudy:spy \n    protocol Store {}\n}\n", true),
            ("struct Store {}\r\n// understudy:spy\r\nprotocol Clock {}\r\n", true),
            ("/// Writes `// understudy:spy` for you.\nstruct Marker {}\n", false),
            ("protocol Store {}\n", false),
        ]
    )
    func onlyAMarkerLineCounts(text: String, isMarked: Bool) throws {
        #expect(try target(holding: text).holdsMarkedProtocol == isMarked)
    }

    @Test("A file that can't be read counts as one without the marker")
    func unreadableFileHoldsNoMarker() {
        let files = [folder.appendingPathComponent("Missing.swift")]

        #expect(!SpiesTarget(name: "Exporter", moduleName: "Exporter", swiftFiles: files).holdsMarkedProtocol)
    }

    /// The target `Exporter`, with two files, the second holding `text`.
    private func target(holding text: String) throws -> SpiesTarget {
        let plain = folder.appendingPathComponent("Plain.swift")
        let marked = folder.appendingPathComponent("Marked.swift")
        try "struct Plain {}\n".write(to: plain, atomically: true, encoding: .utf8)
        try text.write(to: marked, atomically: true, encoding: .utf8)
        let files = [plain, marked]
        return SpiesTarget(name: "Exporter", moduleName: "Exporter", swiftFiles: files)
    }
}

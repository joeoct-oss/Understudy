//
//  UnderstudySpiesToolTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import SwiftParser
import SwiftSyntax
import Testing
import UnderstudySpiesTool
import UnderstudySpyWriting

/// What the build sees from `understudy-spies`: every file each command names, written only when it
/// is missing or its content changes, its problems printed one a line, and the exit status that
/// stops the build on an error. A class, so each test removes its folder when it ends.
@Suite("The understudy-spies tool writes the files it names and stops the build on an error")
final class UnderstudySpiesToolTests {
    /// A folder of its own for each test's files.
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("understudy-spies-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test("write leaves both spy files and the list, even for a module with no marked protocol")
    func writeLeavesEveryOutput() throws {
        let sources = try responseFile(listing: file("Plain.swift", "public protocol Plain {}"))

        let (status, printed) = run(write(sources: sources))

        #expect(status == 0)
        #expect(printed.isEmpty)
        #expect(try text("Public.swift").contains("\n// Domain's public protocols.\n"))
        #expect(try text("Internal.swift").contains("\n// Domain's internal protocols.\n"))
        let list = try JSONDecoder().decode(ModuleSpyList.self, from: Data(try listed("List.swift").utf8))
        #expect(list == ModuleSpyList(module: "Domain", marked: [], parents: [], macroSpied: []))
    }

    @Test("The notes at the top of the tool's files end by column 100, whatever the module's name is")
    func writtenNotesFitInAHundredColumns() throws {
        let module = String(repeating: "Warehouse", count: 4) + "Desk"
        let sources = try responseFile(listing: file("Plain.swift", "public protocol Plain {}"))
        let lists = try responseFile(listing: spyList("Domain.swift", module: "Domain", marking: "Cache"))

        let (written, _) = run(write(sources: sources, module: module))
        let (checked, _) = run("check", "--lists", lists, "--output", path("Check.swift").path)

        #expect(written == 0)
        #expect(checked == 0)
        // With no marked protocol, each file holds its note and nothing else.
        let notes = try text("Public.swift") + text("Internal.swift") + text("Check.swift") + CommentFile.note
        #expect(notes.split(separator: "\n").allSatisfy { line in line.hasPrefix("// ") && line.count <= 100 })
    }

    @Test("write writes the spies, skips a name the test target declares, and prints each problem")
    func writeWritesSpiesAndPrintsProblems() throws {
        let store = try file("Store.swift", "// understudy:spy\npublic protocol Store {\n    func save()\n}\n")
        let cache = try file(
            "Cache.swift",
            "// understudy:spy\nprotocol Cache {}\n// Understudy: spy\nstruct Note {}\n"
        )
        let sources = try responseFile(listing: store, cache)
        let names = try listFile("Names.swift", holding: "CacheSpy\n")

        let (status, printed) = run(write(sources: sources, testNames: names))

        #expect(status == 0)
        #expect(try text("Public.swift").contains("final class StoreSpy: Store"))
        #expect(!(try text("Internal.swift").contains("CacheSpy")))
        let expected = [
            "\(cache):2:10: remark: the test target already declares 'CacheSpy', so no spy is written for "
                + "'Cache'; remove that one to use the written spy",
            "\(cache):3:1: warning: '// Understudy: spy' looks like the spy marker, which is written exactly "
                + "`// understudy:spy`, so no spy is written for it",
        ]
        #expect(printed == expected)
    }

    @Test("write exits with 1 when a marked protocol can't get a spy, so the build stops")
    func writeFailsOnAnError() throws {
        let counter = try file("Counter.swift", "// understudy:spy\nprotocol Counter {\n    mutating func add()\n}\n")
        let sources = try responseFile(listing: counter)

        let (status, printed) = run(write(sources: sources))

        #expect(status == 1)
        #expect(printed.count == 1)
        #expect(printed.first?.hasPrefix("\(counter):3:19: error: 'add' is mutating") == true)
    }

    @Test("write still writes its three files when it can't read its sources, and exits with 1")
    func writeNamesItsOutputsOnAReadError() throws {
        let (status, printed) = run(write(sources: path("Missing.txt").path))

        #expect(status == 1)
        #expect(printed.count == 1)
        #expect(printed.first?.hasPrefix("error: ") == true)
        #expect(try text("Public.swift").contains("\n// Domain's public protocols.\n"))
        #expect(try text("Internal.swift").contains("\n// Domain's internal protocols.\n"))
        #expect(try listed("List.swift").contains("\"module\" : \"Domain\""))
    }

    @Test("write names a source file that isn't UTF-8 at its first line, and says how to save it")
    func writeNamesASourceThatIsNotUTF8() throws {
        let strings = try fileInUTF16("Strings.swift")
        let store = try file("Store.swift", "// understudy:spy\npublic protocol Store {}\n")

        let (status, printed) = run(write(sources: try responseFile(listing: store, strings)))

        #expect(status == 1)
        let expected = [
            "\(strings):1:1: error: understudy-spies can't read this file as UTF-8, so it can't look for "
                + "`// understudy:spy` in Domain. Save the file as UTF-8."
        ]
        #expect(printed == expected)
    }

    @Test("test-names names a test file that isn't UTF-8 at its first line, and says how to save it")
    func testNamesNamesASourceThatIsNotUTF8() throws {
        let tests = try fileInUTF16("StoreTests.swift")
        let sources = try responseFile(listing: tests)

        let (status, printed) = run("test-names", "--sources", sources, "--output", path("Names.swift").path)

        #expect(status == 1)
        let expected = [
            "\(tests):1:1: error: understudy-spies can't read this file as UTF-8, so it can't look for "
                + "the types the test target declares. Save the file as UTF-8."
        ]
        #expect(printed == expected)
    }

    @Test("write still writes its three files when it can't read one of the sources")
    func expectedFilesAreWrittenWhenASourceCannotBeRead() throws {
        let sources = try responseFile(listing: fileInUTF16("Strings.swift"))

        #expect(run(write(sources: sources)).status == 1)

        #expect(try text("Public.swift").contains("\n// Domain's public protocols.\n"))
        #expect(try text("Internal.swift").contains("\n// Domain's internal protocols.\n"))
        #expect(try listed("List.swift").contains("\"module\" : \"Domain\""))
    }

    @Test("A source file that isn't there gives its path and the system's reason, with no advice about its encoding")
    func missingSourceGivesItsPathAndTheReason() throws {
        let missing = path("Gone.swift")
        let reading = Result { try Data(contentsOf: missing) }
        // `#expect(throws:)` gives the error back only from Swift 6.1.
        guard case .failure(let reason) = reading else {
            Issue.record("The file is there.")
            return
        }

        let (status, printed) = run(write(sources: try responseFile(listing: missing.path)))

        #expect(status == 1)
        let expected = [
            "\(missing.path):1:1: error: understudy-spies can't read this file, so it can't look for "
                + "`// understudy:spy` in Domain. \(reason.localizedDescription)"
        ]
        #expect(printed == expected)
    }

    @Test("test-names writes the names the test target declares, and leaves the file alone when they don't change")
    func testNamesRewritesOnlyOnChange() throws {
        let tests = try file(
            "StoreTests.swift",
            "struct StoreTests {}\nfinal class TokenCacheSpy {}\nextension String {}\n"
                + "#if os(macOS)\nstruct DockSpy {}\n#endif\n"
        )
        let sources = try responseFile(listing: tests)
        let output = path("Names.swift").path
        let arguments = ["test-names", "--sources", sources, "--output", output]

        #expect(run(arguments).status == 0)
        #expect(try listed("Names.swift") == "StoreTests\nTokenCacheSpy\nDockSpy\tos(macOS)\n")
        #expect(try text("Names.swift").hasPrefix(CommentFile.note))
        let past = Date(timeIntervalSince1970: 1_000_000)
        let attributes: [FileAttributeKey: Any] = [.modificationDate: past]
        try FileManager.default.setAttributes(attributes, ofItemAtPath: output)
        #expect(run(arguments).status == 0)
        let date = try FileManager.default.attributesOfItem(atPath: output)[.modificationDate] as? Date

        #expect(date == past)
    }

    @Test("test-names lists nothing of a test file that uses spies and declares none, which no spy can clash with")
    func testNamesSkipsFilesThatDeclareNoSpy() throws {
        let uses = try file(
            "StoreTests.swift",
            "import StoreKit\nstruct StoreTests {\n    let store = StoreSpy(load: 1)\n    let calls: StoreSpyCalls\n}\n"
        )
        let output = path("Names.swift").path

        #expect(run("test-names", "--sources", try responseFile(listing: uses), "--output", output).status == 0)
        #expect(try listed("Names.swift").isEmpty)
    }

    @Test(
        "test-names finds a spy however its declaration is written",
        arguments: [
            "class StoreSpy {}", "enum\tStoreSpy {}", "struct `StoreSpy` {}", "actor StoreSpy<Value> {}",
            "typealias StoreSpy = Int", "protocol StoreSpy{}", "class\n    StoreSpy {}", "class\r\nStoreSpy {}",
            "class /* by hand */ StoreSpy {}", "class/**/StoreSpy {}", "class // by hand\nStoreSpy {}",
            "struct StoreTests { let store = StoreSpy() }; final class StoreSpy {}",
        ]
    )
    func testNamesFindsEverySpy(_ declaration: String) throws {
        let tests = try file("StoreTests.swift", declaration)
        let output = path("Names.swift").path

        #expect(run("test-names", "--sources", try responseFile(listing: tests), "--output", output).status == 0)
        #expect(try listed("Names.swift").split(separator: "\n").contains("StoreSpy"))
    }

    @Test("test-names still writes its file, with no names, when it can't read the test target's files")
    func testNamesNamesItsOutputOnAReadError() throws {
        let missing = path("Missing.txt").path
        let output = path("Names.swift").path

        let (status, printed) = run("test-names", "--sources", missing, "--output", output)

        #expect(status == 1)
        #expect(printed.count == 1)
        #expect(printed.first?.hasPrefix("error: ") == true)
        #expect(try listed("Names.swift").isEmpty)
    }

    @Test("check writes its empty file, and exits with 1 on a clash across modules")
    func checkReportsAcrossModules() throws {
        let domain = try spyList("Domain.swift", module: "Domain", marking: "TokenCache")
        let remote = try spyList("Remote.swift", module: "Remote", marking: "TokenCache")
        let output = path("Check.swift").path

        let (status, printed) = run(
            "check",
            "--lists",
            try responseFile(listing: domain, remote),
            "--output",
            output
        )

        #expect(status == 1)
        #expect(printed.count == 2)
        #expect(printed.allSatisfy { line in line.contains("error: 'TokenCache' is marked in") })
        #expect(try text("Check.swift").hasPrefix("// Checked by understudy-spies"))
    }

    @Test("check exits with 0 when the modules agree")
    func checkPassesCleanLists() throws {
        let domain = try spyList("Domain.swift", module: "Domain", marking: "UserStorage")
        let lists = try responseFile(listing: domain)

        let (status, printed) = run("check", "--lists", lists, "--output", path("Check.swift").path)

        #expect(status == 0)
        #expect(printed.isEmpty)
    }

    @Test("write and check leave their files alone when nothing changed, so the tests aren't compiled again")
    func unchangedOutputsKeepTheirDates() throws {
        let store = try file("Store.swift", "// understudy:spy\npublic protocol Store {}\n")
        let sources = try responseFile(listing: store)
        let lists = try responseFile(listing: path("List.swift").path)
        let check = ["check", "--lists", lists, "--output", path("Check.swift").path]
        #expect(run(write(sources: sources)).status == 0)
        #expect(run(check).status == 0)
        let outputs = ["Public.swift", "Internal.swift", "List.swift", "Check.swift"]
        let past = Date(timeIntervalSince1970: 1_000_000)
        let attributes: [FileAttributeKey: Any] = [.modificationDate: past]
        for output in outputs {
            try FileManager.default.setAttributes(attributes, ofItemAtPath: path(output).path)
        }

        #expect(run(write(sources: sources)).status == 0)
        #expect(run(check).status == 0)

        for output in outputs {
            let date = try FileManager.default.attributesOfItem(atPath: path(output).path)[.modificationDate] as? Date
            #expect(date == past, "\(output) was written again")
        }
    }

    @Test(
        "A wrong call prints what is wrong and the usage, and exits with 2",
        arguments: [
            ([], "error: no command"),
            (["scan"], "error: unknown command 'scan'"),
            (["check", "--lists"], "error: expected '--<option> <value>' at '--lists'"),
            (["check", "lists", "file"], "error: expected '--<option> <value>' at 'lists'"),
            (["test-names", "--sources", "file"], "error: missing --output"),
        ]
    )
    func wrongCallPrintsUsage(arguments: [String], message: String) {
        let (status, printed) = run(arguments)

        #expect(status == 2)
        let expected = [message + "\n" + SpiesTool.usage]
        #expect(printed == expected)
    }

    @Test("A file the tool can't read is an error, and exits with 1")
    func unreadableFileIsAnError() {
        let (status, printed) = run(
            "check",
            "--lists",
            path("Missing.txt").path,
            "--output",
            path("Check.swift").path
        )

        #expect(status == 1)
        #expect(printed.count == 1)
        #expect(printed.first?.hasPrefix("error: ") == true)
    }

    @Test(
        "A list that isn't a comment the tool wrote is an error, and exits with 1",
        arguments: ["{}\n", CommentFile.note + "{}\n"]
    )
    func foreignListIsAnError(content: String) throws {
        let foreign = try file("Foreign.swift", content)
        let lists = try responseFile(listing: foreign)

        let (status, printed) = run("check", "--lists", lists, "--output", path("Check.swift").path)

        #expect(status == 1)
        let expected = ["error: \(foreign) isn't a list understudy-spies wrote"]
        #expect(printed == expected)
        #expect(try text("Check.swift").hasPrefix("// Checked by understudy-spies"))
    }

    @Test("A list holding a `/*`, such as in a path, stays a Swift file of comments and reads back whole")
    func listWithACommentOpenerStaysComments() throws {
        let content = "{\"path\" : \"\\/tmp\\/*\\/Store.swift\"}\n\n*/\n"
        let list = try listFile("Odd.swift", holding: content)

        let tree = Parser.parse(source: try text("Odd.swift"))

        #expect(!tree.hasError)
        #expect(tree.statements.isEmpty)
        #expect(try CommentFile.content(of: list) == content)
    }

    /// Runs the tool with `arguments`, and gives its status and the lines it printed.
    private func run(_ arguments: String...) -> (status: Int32, printed: [String]) {
        run(arguments)
    }

    /// Runs the tool with `arguments`, and gives its status and the lines it printed.
    private func run(_ arguments: [String]) -> (status: Int32, printed: [String]) {
        // `var` because the tool prints into it, a line at a time.
        var printed: [String] = []
        let status = SpiesTool.run(arguments) { line in printed.append(line) }
        return (status, printed)
    }

    /// The `write` call for `module`, with its outputs in the test's folder.
    private func write(sources: String, module: String = "Domain", testNames: String? = nil) -> [String] {
        [
            "write", "--module", module, "--sources", sources,
            "--test-names", testNames ?? (try? listFile("NoNames.swift", holding: "")) ?? "",
            "--public-spies", path("Public.swift").path, "--internal-spies", path("Internal.swift").path,
            "--list", path("List.swift").path,
        ]
    }

    /// The URL of `name` in the test's folder.
    private func path(_ name: String) -> URL {
        folder.appendingPathComponent(name)
    }

    /// The text of `name` in the test's folder.
    private func text(_ name: String) throws -> String {
        try String(contentsOf: path(name), encoding: .utf8)
    }

    /// What the list `name` in the test's folder holds, in its comment.
    private func listed(_ name: String) throws -> String {
        try CommentFile.content(of: path(name).path)
    }

    /// Writes `text` to `name` in the test's folder, and gives its path.
    private func file(_ name: String, _ text: String) throws -> String {
        try text.write(to: path(name), atomically: true, encoding: .utf8)
        return path(name).path
    }

    /// Writes a source file saved as UTF-16 to `name` in the test's folder, and gives its path.
    private func fileInUTF16(_ name: String) throws -> String {
        try "let greeting = \"Hello\"\n".write(to: path(name), atomically: true, encoding: .utf16)
        return path(name).path
    }

    /// Writes a list holding `text` to `name` in the test's folder, as the tool writes one, and
    /// gives its path.
    private func listFile(_ name: String, holding text: String) throws -> String {
        try listFile(name, holding: Data(text.utf8))
    }

    /// Writes a list holding `content` to `name` in the test's folder, as the tool writes one, and
    /// gives its path.
    private func listFile(_ name: String, holding content: Data) throws -> String {
        try CommentFile.data(holding: content).write(to: path(name))
        return path(name).path
    }

    /// A response file listing `paths`, one a line.
    private func responseFile(listing paths: String...) throws -> String {
        try file("Response-\(UUID().uuidString).txt", paths.joined(separator: "\n") + "\n")
    }

    /// A spy list of `module` marking `name`, written as `write` writes it.
    private func spyList(_ fileName: String, module: String, marking name: String) throws -> String {
        let place = SourcePlace(path: "\(module)/\(name).swift", line: 2, column: 10)
        let marked = [ModuleSpyList.Marked(name: name, place: place)]
        let parents = [ModuleSpyList.Parent]()
        let list = ModuleSpyList(module: module, marked: marked, parents: parents, macroSpied: [String]())
        return try listFile(fileName, holding: try JSONEncoder().encode(list) + Data("\n".utf8))
    }
}

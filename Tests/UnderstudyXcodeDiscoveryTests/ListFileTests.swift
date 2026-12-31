//
//  ListFileTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyXcodeDiscovery

/// `understudy-spies.txt`, which names modules a project file doesn't lead to and replaces those
/// found another way.
@Suite("The list file names the modules to read")
struct ListFileTests {
    let project: ProjectOnDisk

    init() throws {
        project = try ProjectOnDisk()
        try project.write("public protocol Store {}", to: "Packages/Domain/Sources/Store.swift")
    }

    @Test("A module it names is read from the folder it gives, spaces in the path included")
    func listedModuleIsRead() throws {
        try project.write("public protocol Clock {}", to: "Packages/Time Kit/Clock.swift")
        let list =
            "# Modules in the workspace\n\nDomain ../../Packages/Domain/Sources\n  Clocks\t../../Packages/Time Kit \n"
        try project.write(list, to: "App/AppTests/understudy-spies.txt")

        let modules = try project.moduleList()

        let expected = ["Domain: Packages/Domain/Sources/Store.swift", "Clocks: Packages/Time Kit/Clock.swift"]
        #expect(modules == expected)
    }

    @Test("Every Swift file in the folder a line gives, and in the folders inside it, is read, and no other file")
    func nestedFilesAreRead() throws {
        try project.write("public protocol Cache {}", to: "Packages/Domain/Sources/Caching/Disk/Cache.swift")
        try project.write("# Domain", to: "Packages/Domain/Sources/Caching/README.md")
        try project.write("Domain ../../Packages/Domain/Sources", to: "App/AppTests/understudy-spies.txt")

        let modules = try project.moduleList()

        let sources = "Packages/Domain/Sources"
        let expected = ["Domain: \(sources)/Caching/Disk/Cache.swift, \(sources)/Store.swift"]
        #expect(modules == expected)
    }

    @Test(
        "It is found in the folder the test files share or any above it in the project, the nearest first",
        arguments: ["App/AppTests/Unit", "App/AppTests", "App"]
    )
    func listIsFoundAboveTheTests(folder: String) throws {
        try project.addTarget("AppTests", files: ["AppTests/Unit/Cart/Cart.swift", "AppTests/Unit/Login.swift"])
        project.link("Understudy", to: "AppTests", from: "remote")
        let path = "\(project.root.path)/Packages/Domain/Sources"
        try project.write("Wrong \(path)", to: "understudy-spies.txt")
        try project.write("Domain \(path)", to: "\(folder)/understudy-spies.txt")

        let found = try project.moduleList()
        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(found == expected)
    }

    @Test("Of two list files above the tests, the nearest one counts, alone")
    func nearestListCounts() throws {
        let path = "\(project.root.path)/Packages/Domain/Sources"
        try project.write("Wrong \(path)", to: "App/understudy-spies.txt")
        try project.write("Domain \(path)", to: "App/AppTests/understudy-spies.txt")

        let found = try project.moduleList()
        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(found == expected)
    }

    @Test("Tests kept outside the project's folder have it beside them")
    func testsOutsideTheProjectHaveTheirOwnList() throws {
        try project.addTarget("AppTests", files: ["../Tests/CartTests.swift"])
        project.link("Understudy", to: "AppTests", from: "remote")
        try project.write("Domain ../Packages/Domain/Sources", to: "Tests/understudy-spies.txt")

        let found = try project.moduleList()
        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(found == expected)
    }

    @Test("A test target with no Swift file yet finds it in the project's folder")
    func emptyTestTargetFindsTheProjectsList() throws {
        try project.addTarget("AppTests", files: [])
        project.link("Understudy", to: "AppTests", from: "remote")
        try project.write("Domain ../Packages/Domain/Sources", to: "App/understudy-spies.txt")

        let found = try project.moduleList()
        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(found == expected)
    }

    @Test("A module it names replaces the one found under that name")
    func listedModuleReplacesTheFoundOne() throws {
        try project.addTarget("Domain", files: ["Domain/Old.swift"])
        project.linkTarget("Domain", to: "AppTests")
        try project.write("Domain ../../Packages/Domain/Sources", to: "App/AppTests/understudy-spies.txt")

        let found = try project.moduleList()
        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(found == expected)
    }

    @Test("A module found under a wrong name is put right by naming its folder")
    func listedFolderRenamesTheFoundModule() throws {
        try project.addTarget("Shop", files: ["Shop/Cart.swift"])
        project.linkTarget("Shop", to: "AppTests")
        try project.write("Storefront ../Shop", to: "App/AppTests/understudy-spies.txt")

        let found = try project.moduleList()
        let expected = ["Storefront: App/Shop/Cart.swift"]
        #expect(found == expected)
    }

    @Test("A line for a module, or for a folder in a package that hides its targets, ends the warning about it")
    func listedModuleEndsTheWarning() throws {
        let manifest = """
            let package = Package(
                name: "Kit",
                products: [.library(name: "Kit", targets: kitTargets)],
                targets: [.target(name: "KitCore", path: "Core")]
            )
            """
        try project.writePackage(at: "Packages/Kit", manifest: manifest, sources: ["Core"])
        project.addPackageReference("../Packages/Kit")
        project.link("Kit", to: "AppTests")
        project.link("Domain", to: "AppTests")
        project.link("Forgotten", to: "AppTests")
        let list = "Domain ../../Packages/Domain/Sources\nKitCore ../../Packages/Kit/Core"
        try project.write(list, to: "App/AppTests/understudy-spies.txt")

        let warnings = try project.testedModules().warnings

        #expect(warnings.count == 1)
        #expect(warnings.first?.contains("the Swift files of 'Forgotten'") == true)
    }

    @Test("A line for one module of a package doesn't end the warning about another")
    func listedModuleEndsOnlyItsOwnWarning() throws {
        let manifest = """
            let package = Package(
                name: "Kit",
                products: [
                    .library(name: "ReadAPI", targets: ["ReadCore"]),
                    .library(name: "WriteAPI", targets: ["WriteCore"]),
                ],
                targets: [.target(name: "ReadCore", path: read), .target(name: "WriteCore", path: write)]
            )
            """
        try project.writePackage(at: "Packages/Kit", manifest: manifest, sources: ["Write"])
        project.addPackageReference("../Packages/Kit")
        project.link("ReadAPI", to: "AppTests")
        project.link("WriteAPI", to: "AppTests")
        try project.write("WriteCore ../../Packages/Kit/Write", to: "App/AppTests/understudy-spies.txt")

        let warnings = try project.testedModules().warnings

        #expect(warnings.count == 1)
        #expect(warnings.first?.contains("the Swift files of 'ReadCore'") == true)
    }

    @Test("A module named twice is read once, from its first line, even with no project file to read")
    func moduleNamedTwiceIsReadOnce() throws {
        try project.write("public protocol Clock {}", to: "Packages/Time/Clock.swift")
        let lines = "Domain ../../Packages/Domain/Sources\nDomain ../../Packages/Time"
        try project.write(lines, to: "App/AppTests/understudy-spies.txt")
        let broken = try project.write("not a project", to: "App/Broken.xcodeproj/project.pbxproj")
            .deletingLastPathComponent()

        let found = try project.moduleList()
        let withoutProject = try XcodeTestedModules(of: "AppTests", in: broken, swiftFiles: project.swiftFiles)

        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(found == expected)
        #expect(withoutProject.list(from: project.root) == expected)
    }

    @Test("A line that names a module again replaces no other module and ends no warning")
    func repeatedLineHasNoEffect() throws {
        let manifest = """
            let package = Package(name: "Kit", products: [.library(name: "Kit", targets: kitTargets)], targets: [])
            """
        try project.writePackage(at: "Packages/Kit", manifest: manifest, sources: ["Core"])
        project.addPackageReference("../Packages/Kit")
        project.link("Kit", to: "AppTests")
        try project.addTarget("Shop", files: ["Shop/Cart.swift"])
        project.linkTarget("Shop", to: "AppTests")
        let folders = ["../../Packages/Domain/Sources", "../Shop", "../../Packages/Kit/Core"]
        let list = folders.map { folder in "Domain \(folder)" }.joined(separator: "\n")
        try project.write(list, to: "App/AppTests/understudy-spies.txt")

        let tested = try project.testedModules()

        let modules = ["Shop: App/Shop/Cart.swift", "Domain: Packages/Domain/Sources/Store.swift"]
        #expect(tested.list(from: project.root) == modules)
        #expect(tested.warnings.count == 1)
        #expect(tested.warnings.first?.contains("the Swift files of 'Kit'") == true)
    }

    @Test("A later line for the same module isn't read, so its folder may be gone")
    func repeatedLineMayBeStale() throws {
        try project.write(
            "Domain ../../Packages/Domain/Sources\nDomain ../../Old/Domain\n",
            to: "App/AppTests/understudy-spies.txt"
        )

        let found = try project.moduleList()
        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(found == expected)
    }

    @Test("A line that isn't a module and a folder stops the build at that line")
    func wrongLineStopsTheBuild() throws {
        try project.write("# Modules\n\nDomain\n", to: "App/AppTests/understudy-spies.txt")

        #expect(
            project.failure()
                == "/App/AppTests/understudy-spies.txt:3: GenerateSpiesPlugin: expected a module and the folder of its "
                + "Swift files, such as 'Domain ../Packages/Domain/Sources/Domain'."
        )
    }

    @Test(
        "A name no import can use stops the build at its line, with the name Xcode gives the module",
        arguments: [("Domain-Core", "Domain_Core"), ("Domain.Core", "Domain_Core"), ("3DModels", "_DModels")]
    )
    func listFileNameMustBeAnIdentifier(name: String, moduleName: String) throws {
        try project.write("# Modules\n\(name) ../../Packages/Domain/Sources\n", to: "App/AppTests/understudy-spies.txt")

        #expect(
            project.failure()
                == "/App/AppTests/understudy-spies.txt:2: GenerateSpiesPlugin: '\(name)' isn't a module name. Write "
                + "the name an import uses, '\(moduleName)'."
        )
    }

    @Test("The name an import uses for a target with a `-` in its name reads")
    func listFileNameWithAnUnderscoreReads() throws {
        try project.write("Domain_Core ../../Packages/Domain/Sources\n", to: "App/AppTests/understudy-spies.txt")

        let modules = try project.moduleList()

        let expected = ["Domain_Core: Packages/Domain/Sources/Store.swift"]
        #expect(modules == expected)
    }

    @Test("A list file saved as UTF-16 stops the build with its path and how to save it")
    func listFileThatIsNotUTF8IsNamed() throws {
        let list = try project.write("", to: "App/AppTests/understudy-spies.txt")
        try "Domain ../../Packages/Domain/Sources\n".write(to: list, atomically: true, encoding: .utf16)

        #expect(
            project.failure()
                == "/App/AppTests/understudy-spies.txt:1: GenerateSpiesPlugin: can't read this file as UTF-8. Save "
                + "the file as UTF-8."
        )
    }

    @Test("A list file the system can't read stops the build with its path and the system's reason")
    func unreadableListFileGivesItsPathAndTheReason() throws {
        let folder = try project.write("", to: "App/AppTests/understudy-spies.txt/Notes.txt")
            .deletingLastPathComponent()
        let reading = Result { try Data(contentsOf: folder) }
        // `#expect(throws:)` gives the error back only from Swift 6.1.
        guard case .failure(let reason) = reading else {
            Issue.record("A folder can be read as a file here.")
            return
        }

        #expect(
            project.failure()
                == "/App/AppTests/understudy-spies.txt:1: GenerateSpiesPlugin: can't read this file. "
                + reason.localizedDescription
        )
    }

    @Test(
        "A list file that starts with a byte order mark reads from its first line",
        arguments: ["", "# Modules\n"]
    )
    func listFileWithAByteOrderMarkReads(firstLine: String) throws {
        let list = "\u{FEFF}\(firstLine)Domain ../../Packages/Domain/Sources\n"
        try project.write(list, to: "App/AppTests/understudy-spies.txt")

        let modules = try project.moduleList()

        let expected = ["Domain: Packages/Domain/Sources/Store.swift"]
        #expect(modules == expected)
    }

    @Test("A folder with no Swift file stops the build at its line")
    func emptyFolderStopsTheBuild() throws {
        try project.write("Domain ../../Packages/Domian", to: "App/AppTests/understudy-spies.txt")

        #expect(
            project.failure()
                == "/App/AppTests/understudy-spies.txt:1: GenerateSpiesPlugin: no Swift file for 'Domain' in "
                + "/Packages/Domian."
        )
    }
}

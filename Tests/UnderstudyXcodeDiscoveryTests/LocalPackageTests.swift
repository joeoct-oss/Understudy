//
//  LocalPackageTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyXcodeDiscovery

/// The modules a test target links from packages on the same machine, and the message when a
/// package doesn't show where they are.
@Suite("The modules of local packages are found from their manifests")
struct LocalPackageTests {
    let project: ProjectOnDisk

    /// What the plugin says when it can't find `Domain`.
    private var domainWarning: String {
        "GenerateSpiesPlugin: can't find the Swift files of 'Domain', which 'AppTests' links, so its marked "
            + "protocols get no spies. Add a line with its module and the folder of its Swift files to "
            + "understudy-spies.txt in the test target's folder, such as 'Domain ../Packages/Domain/Sources/Domain'."
    }

    init() throws {
        project = try ProjectOnDisk()
        project.link("Domain", to: "AppTests")
    }

    /// A manifest with one library, `Domain`, of `libraryTargets`, and `targets`.
    private func manifest(libraryTargets: String = "[\"Domain\"]", targets: String) -> String {
        """
        let package = Package(
            name: "Domain",
            products: [.library(name: "Domain", targets: \(libraryTargets))],
            targets: [\(targets)]
        )
        """
    }

    @Test("A module is found in each folder SwiftPM looks in", arguments: ["Sources", "Source", "src", "srcs"])
    func moduleIsFoundWhereSwiftPMLooks(folder: String) throws {
        let targets = ".target(name: \"Domain\")"
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["\(folder)/Domain"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/\(folder)/Domain/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A target with its own path is read from there, whatever comments and other targets stand around it")
    func customPathIsFound() throws {
        let targets = """
            // .target(name: "Domain", path: "Old")
            /* .target(name: "Domain", path: "Older") /* nested */ */
            .target(name: "Helpers", path: "Helpers"),
            .target(
                name: "Domain",
                dependencies: ["Helpers", .target(name: "Helpers"), .product(name: "Kit", package: "Kit")],
                path: "Code/Main", // not Code/Old
                swiftSettings: [.define("FAST")]
            ),
            """
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Code/Main", "Old"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Code/Main/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A product brings each of its targets, named as an import names them, and none for a binary one")
    func productBringsItsTargets() throws {
        let targets = """
            .target(name: "Domain-Core"), .target(name: "Models"), .binaryTarget(name: "Engine", path: "Engine.zip")
            """
        try project.writePackage(
            at: "Domain",
            manifest: manifest(libraryTargets: "[\"Domain-Core\", \"Models\", \"Engine\"]", targets: targets),
            sources: ["Sources/Domain-Core", "Sources/Models"]
        )
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = [
            "Domain_Core: Domain/Sources/Domain-Core/Placeholder.swift",
            "Models: Domain/Sources/Models/Placeholder.swift",
        ]
        #expect(found == expected)
    }

    @Test("A dependency on a target, written before the target, doesn't hide the path the target gives")
    func dependencyIsNotTheTarget() throws {
        let targets = """
            .target(name: "Helpers", dependencies: [.target(name: "Domain", condition: .when(platforms: [.iOS]))]),
            .target(name: "Domain", path: "Code/Domain")
            """
        let sources = ["Sources/Domain", "Code/Domain"]
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: sources)
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Code/Domain/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A plugin a target uses doesn't hide the target, even under the same name")
    func usedPluginIsNotTheTarget() throws {
        let targets = ".target(name: \"Domain\", plugins: [.plugin(name: \"Domain\", package: \"Tools\")])"
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Sources/Domain"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Sources/Domain/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A plugin target a product holds is left out, with no warning")
    func pluginTargetIsLeftOut() throws {
        let targets = ".target(name: \"Domain\"), .plugin(name: \"Lint\", capability: .buildTool())"
        try project.writePackage(
            at: "Domain",
            manifest: manifest(libraryTargets: "[\"Domain\", \"Lint\"]", targets: targets),
            sources: ["Sources/Domain"]
        )
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        let modules = ["Domain: Domain/Sources/Domain/Placeholder.swift"]
        #expect(tested.list(from: project.root) == modules)
        #expect(tested.warnings.isEmpty)
    }

    @Test(
        "A text with quotes, brackets, `#`s or comments in it doesn't change how what follows it is read",
        arguments: [
            "#\"one \" quote\"#",
            "##\"a \"# b\"##",
            "#\"\"\"#",
            "\"\"\"\n  one \" quote (\n  \"\"\"",
            "#\"\"\"\n  \"\"\" \\(\n  \"\"\"#",
            "\"an \\\" escape\"",
            "\"\\(folder(\") \\\" (\"))\"",
            "#\"\\#(folder(#\"\"\"#))\"#",
            "\"\\(folder /* ( \" */)\"",
            "\"\"\"\n  \\(folder // ( \"\n  )\n  \"\"\"",
        ]
    )
    func otherTextsAreReadWhole(text: String) throws {
        let targets = ".target(name: \"Notes\", path: \(text)), .target(name: #\"Domain\"#, path: #\"Code\"#)"
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Code"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Code/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test(
        "Only the files a target takes are read: what `sources` names, without what `exclude` names",
        arguments: [
            ("exclude: [\"Legacy\"]", ["Live/Clock.swift", "Placeholder.swift"]),
            ("exclude: [\"Legacy/\", \"Live/Clock.swift\"]", ["Placeholder.swift"]),
            ("sources: [\"Live\", \"Legacy/Old.swift\"]", ["Legacy/Old.swift", "Live/Clock.swift"]),
            ("exclude: [\"Live/Clock.swift\"], sources: [\"Live\", \"Legacy\"]", ["Legacy/Old.swift"]),
        ]
    )
    func targetsOwnFilesAreRead(selection: String, files: [String]) throws {
        let targets = ".target(name: \"Domain\", \(selection))"
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Sources/Domain"])
        for file in ["Legacy/Old.swift", "Live/Clock.swift"] {
            try project.write("public protocol Placeholder {}", to: "Domain/Sources/Domain/\(file)")
        }
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let paths = files.map { file in "Domain/Sources/Domain/\(file)" }
        let expected = ["Domain: \(paths.joined(separator: ", "))"]
        #expect(found == expected)
    }

    @Test(
        "A product whose targets the manifest doesn't show is a warning, never a guess by the product's name",
        arguments: ["domainTargets", "[\"Domain\"] + others", "[name]"]
    )
    func hiddenTargetsAreAWarning(libraryTargets: String) throws {
        let manifest = manifest(libraryTargets: libraryTargets, targets: ".target(name: \"Domain\")")
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Sources/Domain"])
        project.link("Domain", to: "AppTests", from: project.addPackageReference("../Domain"))

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let expected = [domainWarning]
        #expect(tested.warnings == expected)
    }

    @Test("A product with one target the manifest hides still brings the others, and warns about that one")
    func hiddenTargetLeavesTheOthers() throws {
        let targets = ".target(name: \"Models\"), .target(name: \"Domain\", path: sourcesPath)"
        try project.writePackage(
            at: "Domain",
            manifest: manifest(libraryTargets: "[\"Models\", \"Domain\"]", targets: targets),
            sources: ["Sources/Models", "Sources/Domain"]
        )
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        let modules = ["Models: Domain/Sources/Models/Placeholder.swift"]
        #expect(tested.list(from: project.root) == modules)
        let warnings = [domainWarning]
        #expect(tested.warnings == warnings)
    }

    @Test("The package the project file names is the one read, even when another declares the same product")
    func namedPackageIsRead() throws {
        for folder in ["First", "Second"] {
            let targets = ".target(name: \"Domain\")"
            try project.writePackage(at: folder, manifest: manifest(targets: targets), sources: ["Sources/Domain"])
        }
        project.unlinkProducts(from: "AppTests")
        project.link("Understudy", to: "AppTests", from: "remote")
        project.addPackageReference("../First")
        project.link("Domain", to: "AppTests", from: project.addPackageReference("../Second"))

        let found = try project.moduleList()
        let expected = ["Domain: Second/Sources/Domain/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test(
        "A package that is only a folder in the file list is found, wherever its path starts",
        arguments: ["<group>", "SOURCE_ROOT", "<absolute>"]
    )
    func folderInTheFileListIsFound(sourceTree: String) throws {
        let targets = ".target(name: \"Domain\")"
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Sources/Domain"])
        let paths = [
            "<group>": "../Domain", "SOURCE_ROOT": "../Domain", "<absolute>": "\(project.root.path)/Domain",
        ]
        project.addFile("packages", ["isa": "PBXGroup", "path": "Nested/..", "sourceTree": "<group>"])
        let path = paths[sourceTree] ?? ""
        let fields = [
            "isa": "PBXFileReference", "lastKnownFileType": "wrapper", "path": path, "sourceTree": sourceTree,
        ]
        project.addFile("domain", in: "packages", fields)

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Sources/Domain/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A folder the file list can't place, or groups that hold each other, are passed over")
    func unplacedFoldersArePassedOver() throws {
        let folder = ["isa": "PBXFileReference", "lastKnownFileType": "folder", "path": "Domain"]
        project.addFile("built", folder.merging(["sourceTree": "BUILT_PRODUCTS_DIR"]) { _, tree in tree })
        project.addFile("outer", in: "inner", ["isa": "PBXGroup", "sourceTree": "<group>", "children": ["inner"]])
        project.addFile(
            "inner",
            in: nil,
            ["isa": "PBXGroup", "sourceTree": "<group>", "children": ["outer", "loop"]]
        )
        project.addFile("loop", in: nil, folder.merging(["sourceTree": "<group>"]) { _, tree in tree })

        #expect(try project.moduleList().isEmpty)
    }

    @Test("An entry the project file doesn't call a folder isn't read as a package")
    func entryOfNoKindIsPassedOver() throws {
        let targets = ".target(name: \"Domain\")"
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Sources/Domain"])
        project.addFile("other", ["isa": "PBXFileReference", "path": "../Domain", "sourceTree": "<group>"])

        #expect(try project.moduleList().isEmpty)
    }

    @Test("Understudy's own products are never read, whichever package they come from, and nothing is said")
    func understudysProductsAreLeftOut() throws {
        project.unlinkProducts(from: "AppTests")
        for product in ["Understudy", "UnderstudyHTTP", "UnderstudySamples"] {
            project.link(product, to: "AppTests")
        }

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        #expect(tested.warnings.isEmpty)
    }

    @Test("A remote package's product isn't read, and nothing is said about it")
    func remotePackageIsLeftOut() throws {
        project.unlinkProducts(from: "AppTests")
        project.link("Understudy", to: "AppTests", from: "remote")
        project.link("Collections", to: "AppTests", from: "remote")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        #expect(tested.warnings.isEmpty)
    }

    @Test("Understudy as a local package is linked but never read")
    func localUnderstudyIsNotRead() throws {
        let manifest = """
            let package = Package(
                name: "Understudy",
                products: [.library(name: "Understudy", targets: ["Understudy"])],
                targets: [.target(name: "Understudy"), .executableTarget(name: "understudy-spies")]
            )
            """
        try project.writePackage(at: "Understudy", manifest: manifest, sources: ["Sources/Understudy"])
        project.unlinkProducts(from: "AppTests")
        project.addPackageReference("../Understudy")
        project.link("Understudy", to: "AppTests")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        #expect(tested.warnings.isEmpty)
    }

    @Test(
        "A module whose folder the manifest doesn't show is a warning that gives the line to add",
        arguments: [
            ".target(name: \"Domain\", path: sourcesPath)",
            ".target(name: \"Domain\", path: \"Code/\\(name)\")",
            ".target(name: \"Domain\", path: \"Missing\")",
            ".target(name: \"Domain\", path: \"Elsewhere\", exclude: legacyFolders)",
            ".target(name: \"Domain\", path: \"Elsewhere\", sources: [sourcesFolder])",
            ".target(name: \"Domain\", path: \"Elsewhere\", exclude: [\"Placeholder.swift\"])",
            ".target(name: domainName, path: \"Elsewhere\")",
        ]
    )
    func hiddenFolderIsAWarning(target: String) throws {
        try project.writePackage(at: "Domain", manifest: manifest(targets: target), sources: ["Elsewhere"])
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let expected = [domainWarning]
        #expect(tested.warnings == expected)
    }

    @Test(
        "A target the manifest declares is found, whatever else it names with a variable",
        arguments: [
            """
            .target(name: "Domain"),
            .testTarget(name: "DomainTests", dependencies: ["Domain", .target(name: helperName)])
            """,
            ".target(name: \"Domain\"), .target(name: helperName, path: \"Helpers\")",
            ".target(name: \"Domain\", dependencies: [.target(name: helperName)]), .target(name: helperName)",
        ]
    )
    func otherHiddenNamesDoNotMatter(targets: String) throws {
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Sources/Domain"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Sources/Domain/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A dependency chosen with a ternary isn't taken for the target")
    func ternaryDependencyIsNotTheTarget() throws {
        let targets = """
            .testTarget(name: "DomainTests", dependencies: isFull ? extras : [.target(name: "Domain")]),
            .target(name: "Domain", path: "Code")
            """
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Code"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Code/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("Targets kept in a variable are read like those in the package's own list")
    func targetsInAVariableAreFound() throws {
        let manifest = """
            let dependencies: [Package.Dependency] = []
            let targets: [Target] = [.target(name: "Domain"), .target(name: "Models", path: "Models")]
            let package = Package(
                name: "Domain",
                products: [.library(name: "Domain", targets: ["Domain", "Models"])],
                targets: targets
            )
            """
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Sources/Domain", "Models"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Sources/Domain/Placeholder.swift", "Models: Domain/Models/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A dependency kept in a variable isn't taken for a target the manifest hides")
    func dependencyInAVariableIsNotTheTarget() throws {
        let manifest = """
            let shared: [Target.Dependency] = [.target(name: "Domain")]
            let package = Package(
                name: "Domain",
                products: [.library(name: "Domain", targets: ["Domain"])],
                targets: [.target(name: domainName, path: "Code"), .testTarget(name: "Tests", dependencies: shared)]
            )
            """
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Sources/Domain", "Code"])
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let expected = [domainWarning]
        #expect(tested.warnings == expected)
    }

    @Test(
        "A target the manifest hides behind a variable is a warning, even with files in SwiftPM's usual folder",
        arguments: [
            ".target(name: domainName, path: \"Code\")",
            """
            .target(name: domainName, path: "Code"),
            .testTarget(name: "DomainTests", dependencies: [.target(name: "Domain")])
            """,
        ]
    )
    func hiddenTargetIsNotGuessed(targets: String) throws {
        let sources = ["Code", "Sources/Domain"]
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: sources)
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let expected = [domainWarning]
        #expect(tested.warnings == expected)
    }

    @Test("A product no local package declares, such as one from a workspace, is the same warning")
    func unknownPackageIsAWarning() throws {
        project.addPackageReference("../Nowhere")

        let found = try project.testedModules().warnings
        let expected = [domainWarning]
        #expect(found == expected)
    }
}

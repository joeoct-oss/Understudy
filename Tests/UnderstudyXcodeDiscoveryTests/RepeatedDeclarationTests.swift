//
//  RepeatedDeclarationTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyXcodeDiscovery

/// What a manifest that declares a target or a product more than once gives, such as one with a
/// declaration under an `#if` and another under its `#else`.
@Suite("A target or product declared twice is read only when both say the same")
struct RepeatedDeclarationTests {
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

    @Test(
        "A target declared twice with different files is a warning, never a guess at which one the build takes",
        arguments: [
            (".target(name: \"Domain\", path: \"Code\")", ".target(name: \"Domain\", path: \"Legacy\")"),
            (".target(name: \"Domain\", path: \"Code\")", ".target(name: \"Domain\")"),
            (
                ".target(name: \"Domain\", path: \"Code\", exclude: [\"Old.swift\"])",
                ".target(name: \"Domain\", path: \"Code\")"
            ),
            (
                ".target(name: \"Domain\", path: \"Code\", sources: [\"Placeholder.swift\"])",
                ".target(name: \"Domain\", path: \"Code\")"
            ),
            (
                ".target(name: \"Domain\", path: \"Code\")",
                ".binaryTarget(name: \"Domain\", path: \"Domain.xcframework\")"
            ),
            (".target(name: \"Domain\")", ".systemLibrary(name: \"Domain\")"),
        ]
    )
    func targetDeclaredTwiceIsUnreadable(first: String, second: String) throws {
        let targets = "#if os(macOS)\n\(first),\n#else\n\(second),\n#endif"
        let sources = ["Code", "Legacy", "Sources/Domain"]
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: sources)
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let expected = [domainWarning]
        #expect(tested.warnings == expected)
    }

    @Test(
        "A target declared twice through a variable with different files is a warning too",
        arguments: [
            ("let domain: Target = .target(name: \"Domain\")", "[domain]"),
            ("let domain = Target.target(name: \"Domain\")", "[domain]"),
            ("let domain: [Target] = [.target(name: \"Domain\")]", "domain"),
        ]
    )
    func targetDeclaredTwiceInAVariableIsUnreadable(plain: String, targets: String) throws {
        let moved = plain.replacingOccurrences(of: "\"Domain\"", with: "\"Domain\", path: \"Code\"")
        let manifest = """
            #if os(macOS)
            \(plain)
            #else
            \(moved)
            #endif
            let package = Package(
                name: "Domain",
                products: [.library(name: "Domain", targets: ["Domain"])],
                targets: \(targets)
            )
            """
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Code", "Sources/Domain"])
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let expected = [domainWarning]
        #expect(tested.warnings == expected)
    }

    @Test("A target declared twice with the same files reads as one, whatever else the two say")
    func declarationsThatAgreeReadAsOne() throws {
        let targets = """
            #if os(macOS)
            .target(name: "Domain", dependencies: ["Keychain"], path: "Code", exclude: ["Old.swift"]),
            #else
            .target(name: "Domain", path: "Code", exclude: ["Old.swift"]),
            #endif
            """
        try project.writePackage(at: "Domain", manifest: manifest(targets: targets), sources: ["Code"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Code/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A dependency on a target, kept in a variable, isn't a second declaration of it")
    func dependencyOnATargetIsNotASecondDeclaration() throws {
        let manifest = """
            let shared: [Target.Dependency] = [.target(name: "Domain"), .target(name: "Engine")]
            let package = Package(
                name: "Domain",
                products: [.library(name: "Domain", targets: ["Domain", "Engine"])],
                targets: [
                    .target(name: "Domain", path: "Code"),
                    .binaryTarget(name: "Engine", path: "Engine.xcframework"),
                    .testTarget(name: "Tests", dependencies: shared),
                ]
            )
            """
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Code", "Sources/Domain"])
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        let modules = ["Domain: Domain/Code/Placeholder.swift"]
        #expect(tested.list(from: project.root) == modules)
        #expect(tested.warnings.isEmpty)
    }

    @Test(
        "A dependency on a target after a variable typed as one isn't a second declaration of it",
        arguments: [
            "let domain: Target = .target(name: \"Domain\", path: \"Code\")\nshared.append(.target(name: \"Domain\"))",
            "let domain: [Target] = [.target(name: \"Domain\", path: \"Code\")]\nshared += [.target(name: \"Domain\")]",
            "let domain: Target = options.if\nshared.append(.target(name: \"Domain\"))",
            "let domain: Target = makeDomain\nshared.append(.target(name: \"Domain\"))",
            "do { let domain: Target = .target(name: \"Domain\", path: \"Code\") }; [.target(name: \"Domain\")]",
        ]
    )
    func dependencyAfterATypedVariableIsNotADeclaration(statements: String) throws {
        let targets = ".target(name: \"Domain\", path: \"Code\")"
        let manifest = "\(statements)\n\(manifest(targets: targets))"
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Code", "Sources/Domain"])
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        let modules = ["Domain: Domain/Code/Placeholder.swift"]
        #expect(tested.list(from: project.root) == modules)
        #expect(tested.warnings.isEmpty)
    }

    @Test(
        "Each side of a choice in a variable typed as a target is a declaration",
        arguments: [
            "isMac ? .target(name: \"Domain\", path: \"Code\") : .target(name: \"Domain\")",
            "if isMac { .target(name: \"Domain\", path: \"Code\") } else { .target(name: \"Domain\") }",
            "switch kind { case .mac: .target(name: \"Domain\", path: \"Code\") default: .target(name: \"Domain\") }",
            "0...9 ~= kind ? .target(name: \"Domain\", path: \"Code\") : .target(name: \"Domain\")",
            "0..<9 ~= kind ? .target(name: \"Domain\", path: \"Code\") : .target(name: \"Domain\")",
            "try isMac ? .target(name: \"Domain\", path: \"Code\") : .target(name: \"Domain\")",
        ]
    )
    func bothSidesOfAChoiceAreDeclarations(choice: String) throws {
        let manifest = "let domain: Target = \(choice)\n\(manifest(targets: "domain"))"
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Code", "Sources/Domain"])
        project.addPackageReference("../Domain")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let expected = [domainWarning]
        #expect(tested.warnings == expected)
    }

    @Test("A library declared twice with different targets is a warning, and one declared twice alike is read")
    func productDeclaredTwiceIsUnreadable() throws {
        let manifest = """
            let package = Package(
                name: "Domain",
                products: [
                    .library(name: "Models", targets: ["Models"]),
                    .library(name: "Models", type: .dynamic, targets: ["Models"]),
                    .library(name: "Domain", targets: ["Domain"]),
                    .library(name: "Domain", targets: ["Domain", "Legacy"]),
                ],
                targets: [.target(name: "Domain"), .target(name: "Legacy"), .target(name: "Models")]
            )
            """
        let sources = ["Sources/Domain", "Sources/Legacy", "Sources/Models"]
        try project.writePackage(at: "Domain", manifest: manifest, sources: sources)
        project.addPackageReference("../Domain")
        project.link("Models", to: "AppTests")

        let tested = try project.testedModules()

        let modules = ["Models: Domain/Sources/Models/Placeholder.swift"]
        #expect(tested.list(from: project.root) == modules)
        let warnings = [domainWarning]
        #expect(tested.warnings == warnings)
    }
}

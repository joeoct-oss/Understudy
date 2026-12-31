//
//  ManifestReadingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudyXcodeDiscovery

/// How a package's manifest is read as text, where something that isn't the target stands beside
/// it. The packages themselves are in ``LocalPackageTests``.
@Suite("A local package's targets are read past whatever stands around them")
struct ManifestReadingTests {
    let project: ProjectOnDisk

    init() throws {
        project = try ProjectOnDisk()
        project.link("Domain", to: "AppTests")
    }

    @Test(
        "A target is read past a comment inside its call, and past a helper function whose name ends like a target's",
        arguments: [
            ".target(name: /* the module /* nested */ */ \"Domain\")",
            ".target(name: \"Domain\"), demo_target(name: \"Domain\", path: \"Old\")",
            ".target(name: \"Domain\"), demo2target(name: \"Domain\", path: \"Old\")",
        ]
    )
    func targetIsReadPastWhatStandsAroundIt(targets: String) throws {
        let manifest = """
            let package = Package(
                name: "Domain",
                products: [.library(name: "Domain", targets: ["Domain"])],
                targets: [\(targets)]
            )
            """
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Sources/Domain"])
        project.addPackageReference("../Domain")

        let found = try project.moduleList()
        let expected = ["Domain: Domain/Sources/Domain/Placeholder.swift"]
        #expect(found == expected)
    }

    @Test("A package's own dependencies, or a helper that takes the targets first, don't hide its targets")
    func argumentsAreReadByTheirOwnLabels() throws {
        let manifests = [
            """
            let package = Package(
                name: "Domain",
                products: [.library(name: "Domain", targets: ["Domain"])],
                dependencies: [.package(path: "../Kit")],
                targets: [.target(name: "Domain")]
            )
            """,
            """
            let package = domainPackage(
                targets: [.target(name: "Domain"), .target(name: helperName, path: "Helpers")],
                products: [.library(name: "Domain", targets: ["Domain"])]
            )
            """,
        ]
        project.addPackageReference("../Domain")

        let found = try manifests.flatMap { manifest in
            try project.writePackage(at: "Domain", manifest: manifest, sources: ["Sources/Domain"])
            return try project.moduleList()
        }

        let module = "Domain: Domain/Sources/Domain/Placeholder.swift"
        #expect(found == [String](repeating: module, count: manifests.count))
    }
}

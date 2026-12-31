//
//  ProjectProblemTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyXcodeDiscovery

/// What stops the build, said once with what to do, and what must not stop it.
@Suite("A project the plugin can't use stops the build with one message")
struct ProjectProblemTests {
    /// What to do when the project file leads nowhere.
    private static let listFileAdvice =
        "List the modules to read in understudy-spies.txt in the test target's folder, one a line, such as "
        + "'Domain ../Packages/Domain/Sources/Domain'."

    let project: ProjectOnDisk

    init() throws {
        project = try ProjectOnDisk()
    }

    @Test("A test target that links no Understudy stops the build with what to add")
    func missingUnderstudyStopsTheBuild() {
        project.unlinkProducts(from: "AppTests")
        project.link("Collections", to: "AppTests", from: "remote")
        project.link("UnderstudySamples", to: "AppTests", from: "remote")

        #expect(
            project.failure()
                == "GenerateSpiesPlugin: 'AppTests' runs the spy plugin but doesn't link Understudy, which the spies "
                + "it writes use. Add the Understudy product to it under Build Phases, Link Binary With Libraries."
        )
    }

    @Test(
        "Understudy linked only in the link phase, or brought by UnderstudyHTTP, is enough",
        arguments: [true, false]
    )
    func understudyIsFoundHoweverItIsLinked(inPhaseOnly: Bool) {
        project.unlinkProducts(from: "AppTests")
        if inPhaseOnly {
            project.addFile("spies", in: nil, ["isa": "XCSwiftPackageProductDependency", "productName": "Understudy"])
            project.addFile("entry", in: nil, ["isa": "PBXBuildFile", "productRef": "spies"])
            project.addFile("AppTests.link", in: nil, ["isa": "PBXFrameworksBuildPhase", "files": ["entry"]])
        } else {
            project.link("UnderstudyHTTP", to: "AppTests", from: "remote")
        }

        #expect(project.failure() == nil)
    }

    @Test("Understudy linked by a framework of test helpers is enough, even when targets link each other")
    func understudyThroughAFrameworkIsEnough() throws {
        project.unlinkProducts(from: "AppTests")
        try project.addTarget("Alpha", files: [])
        try project.addTarget("Helpers", files: [])
        project.linkTarget("Alpha", to: "AppTests")
        project.linkTarget("AppTests", to: "Alpha")
        project.linkTarget("Helpers", to: "AppTests")
        project.link("Understudy", to: "Helpers", from: "remote")

        #expect(project.failure() == nil)
    }

    @Test("Targets that link each other and no Understudy stop the build like any other")
    func understudyIsMissingFromALoop() throws {
        project.unlinkProducts(from: "AppTests")
        try project.addTarget("Alpha", files: [])
        project.linkTarget("Alpha", to: "AppTests")
        project.linkTarget("AppTests", to: "Alpha")

        #expect(project.failure()?.contains("'AppTests' runs the spy plugin but doesn't link Understudy") == true)
    }

    @Test("Understudy brought by a local package of test helpers is enough")
    func understudyThroughAPackageIsEnough() throws {
        let manifest = """
            let package = Package(
                name: "Helpers",
                products: [.library(name: "Helpers", targets: ["Helpers"])],
                targets: [.target(name: "Helpers", dependencies: [.product(name: "Understudy", package: "Understudy")])]
            )
            """
        try project.writePackage(at: "Helpers", manifest: manifest, sources: ["Sources/Helpers"])
        project.unlinkProducts(from: "AppTests")
        project.addPackageReference("../Helpers")
        project.link("Helpers", to: "AppTests")

        #expect(project.failure() == nil)
    }

    @Test("A project file that can't be read stops the build, and a list file takes its place")
    func unreadableProjectNeedsAListFile() throws {
        let broken = try project.write("not a project", to: "App/Broken.xcodeproj/project.pbxproj")
            .deletingLastPathComponent()

        let failure = message { try read(broken, target: "AppTests") }
        try project.write("public protocol Store {}", to: "Domain/Store.swift")
        try project.write("Domain ../../Domain", to: "App/AppTests/understudy-spies.txt")
        let modules = try read(broken, target: "AppTests")

        let place = "\(broken.path)/project.pbxproj"
        #expect(failure == "GenerateSpiesPlugin: can't read \(place). \(Self.listFileAdvice)")
        let expected = ["Domain: Domain/Store.swift"]
        #expect(modules == expected)
    }

    @Test("A target the project file doesn't hold stops the build, a list file or not")
    func unknownTargetStopsTheBuild() throws {
        _ = try project.testedModules()
        try project.write("public protocol Store {}", to: "Domain/Store.swift")
        try project.write("Domain ../Domain", to: "App/understudy-spies.txt")
        let file = project.projectFolder.appendingPathComponent("App.xcodeproj")

        let message = message { try read(file, target: "OtherTests") }

        #expect(
            message
                == "GenerateSpiesPlugin: the project file has no target 'OtherTests'. If you just added or renamed it, "
                + "save the project and build again."
        )
    }

    /// The modules of `target` in the project file `file`.
    @discardableResult
    private func read(_ file: URL, target: String) throws -> [String] {
        try XcodeTestedModules(of: target, in: file, swiftFiles: project.swiftFiles).list(from: project.root)
    }

    /// The message `body` throws.
    private func message(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch {
            return "\(error)"
        }
    }
}

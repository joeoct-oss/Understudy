//
//  PlatformFilterTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudyXcodeDiscovery

/// A module linked for some platforms only isn't built for the others, so its spies need the same
/// limit.
@Suite("A module's platform filter becomes the condition its spies are written under")
struct PlatformFilterTests {
    /// A package whose one library, `Domain`, holds one module, `Domain`.
    private static let domainManifest = """
        let package = Package(
            name: "Domain",
            products: [.library(name: "Domain", targets: ["Domain"])],
            targets: [.target(name: "Domain")]
        )
        """

    let project: ProjectOnDisk

    init() throws {
        project = try ProjectOnDisk()
        try project.addTarget("Shop", files: ["Shop/Cart.swift"])
    }

    @Test(
        "A linked framework's filter names its platforms",
        arguments: [
            ("ios", "(os(iOS) && !targetEnvironment(macCatalyst))"),
            ("maccatalyst", "targetEnvironment(macCatalyst)"),
            ("macos", "os(macOS)"),
            ("tvos", "os(tvOS)"),
            ("watchos", "os(watchOS)"),
            ("xros", "os(visionOS)"),
        ]
    )
    func linkFilterGivesTheCondition(platform: String, condition: String) throws {
        let filter = ["platformFilters": [platform]]
        project.linkTarget("Shop", to: "AppTests", filter: filter)

        let expected = ["Shop: \(condition)"]
        #expect(try conditions() == expected)
    }

    @Test("A filter of several platforms lets any of them in, in an order that never changes")
    func severalPlatformsAreJoined() throws {
        let filter = ["platformFilters": ["watchos", "macos"]]
        project.linkTarget("Shop", to: "AppTests", filter: filter)

        let expected = ["Shop: os(macOS) || os(watchOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A link with no filter needs no condition")
    func noFilterNeedsNoCondition() throws {
        project.linkTarget("Shop", to: "AppTests")

        let expected = ["Shop: none"]
        #expect(try conditions() == expected)
    }

    @Test("The app a test target only depends on takes the dependency's filter")
    func dependencyFilterCounts() throws {
        let filter = ["platformFilters": ["macos"]]
        project.depend(on: "Shop", from: "AppTests", filter: filter)

        let expected = ["Shop: os(macOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A framework both linked and depended on takes the link's filter")
    func linkFilterWins() throws {
        let filter = ["platformFilters": ["macos"]]
        project.linkTarget("Shop", to: "AppTests", filter: filter)
        project.depend(on: "Shop", from: "AppTests")

        let expected = ["Shop: os(macOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A package product's filter covers its modules")
    func productFilterCoversItsModules() throws {
        try linkDomain(for: "ios")

        let expected = ["Domain: (os(iOS) && !targetEnvironment(macCatalyst))"]
        #expect(try conditions() == expected)
    }

    @Test("A package product's filter says nothing about a framework linked beside it")
    func productFilterLeavesAFrameworkAlone() throws {
        let macOnly = ["platformFilters": ["macos"]]
        let phoneOnly = ["platformFilters": ["ios"]]
        project.linkTarget("Shop", to: "AppTests", filter: macOnly)
        project.filterProduct("Understudy", of: "AppTests", by: phoneOnly)

        let expected = ["Shop: os(macOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A module two products bring is let in wherever either is")
    func moduleOfTwoProductsTakesBothFilters() throws {
        try linkKitForMac(and: "tvos")

        let expected = ["Kit: os(macOS) || os(tvOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A list file line for a module of two products, one with an unknown platform, reads it everywhere")
    func listedModuleOfTwoProductsWithAnUnknownPlatformIsRead() throws {
        try linkKitForMac(and: "driverkit")
        try project.write("Kit ../../Packages/Kit/Sources/Kit", to: "App/AppTests/understudy-spies.txt")

        let expected = ["Kit: none"]
        #expect(try conditions() == expected)
        #expect(try project.testedModules().warnings.isEmpty)
    }

    @Test("A list file line keeps the filter of the module it replaces")
    func listedModuleKeepsTheFilter() throws {
        let filter = ["platformFilters": ["macos"]]
        project.linkTarget("Shop", to: "AppTests", filter: filter)
        try project.write("Storefront ../Shop", to: "App/AppTests/understudy-spies.txt")

        let expected = ["Storefront: os(macOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A list file line keeps the filter of a product whose files couldn't be found")
    func listedMissingModuleKeepsTheFilter() throws {
        project.link("Domain", to: "AppTests")
        let filter = ["platformFilters": ["macos"]]
        project.filterProduct("Domain", of: "AppTests", by: filter)
        try project.write("Domain ../Shop", to: "App/AppTests/understudy-spies.txt")

        let expected = ["Domain: os(macOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A module with a platform the plugin doesn't know is left out, with a warning")
    func unknownPlatformLeavesTheModuleOut() throws {
        try linkDomain(for: "driverkit")

        let tested = try project.testedModules()

        #expect(tested.modules.isEmpty)
        let warning =
            "GenerateSpiesPlugin: can't tell which platforms 'AppTests' links 'Domain' for, so its marked protocols "
            + "get no spies. Add a line with its module and the folder of its Swift files to understudy-spies.txt in "
            + "the test target's folder, such as 'Domain ../Packages/Domain/Sources/Domain'."
        let expected = [warning]
        #expect(tested.warnings == expected)
    }

    @Test("A list file line brings back a module whose platforms the plugin doesn't know, everywhere")
    func listedModuleWithAnUnknownPlatformIsRead() throws {
        try linkDomain(for: "driverkit")
        try project.write("Domain ../../Packages/Domain/Sources/Domain", to: "App/AppTests/understudy-spies.txt")

        let expected = ["Domain: none"]
        #expect(try conditions() == expected)
        #expect(try project.testedModules().warnings.isEmpty)
    }

    @Test("A list file line with another name takes no filter from a hidden product of its package")
    func listedModuleTakesNoFilterFromItsNeighbour() throws {
        let manifest = """
            let package = Package(
                name: "Kit",
                products: [.library(name: "KitMac", targets: macTargets)],
                targets: [.target(name: "KitMac"), .target(name: "KitUI")]
            )
            """
        let sources = ["Sources/KitMac", "Sources/KitUI"]
        try project.writePackage(at: "Packages/Kit", manifest: manifest, sources: sources)
        project.addPackageReference("../Packages/Kit")
        project.link("KitMac", to: "AppTests")
        let filter = ["platformFilters": ["macos"]]
        project.filterProduct("KitMac", of: "AppTests", by: filter)
        let list = "KitUI ../../Packages/Kit/Sources/KitUI\nKitMac ../../Packages/Kit/Sources/KitMac"
        try project.write(list, to: "App/AppTests/understudy-spies.txt")

        let expected = ["KitUI: none", "KitMac: os(macOS)"]
        #expect(try conditions() == expected)
    }

    @Test("A list file line that renames a module with an unknown platform ends its warning")
    func renamedModuleWithAnUnknownPlatformGivesNoWarning() throws {
        let filter = ["platformFilters": ["driverkit"]]
        project.linkTarget("Shop", to: "AppTests", filter: filter)
        try project.write("Storefront ../Shop", to: "App/AppTests/understudy-spies.txt")

        #expect(try project.testedModules().warnings.isEmpty)
    }

    @Test("A target with an unknown platform and no Swift file gives no warning")
    func targetWithNoSwiftFileGivesNoWarning() throws {
        let files = [String]()
        try project.addTarget("Bridge", files: files)
        let filter = ["platformFilters": ["driverkit"]]
        project.linkTarget("Bridge", to: "AppTests", filter: filter)

        #expect(try project.testedModules().warnings.isEmpty)
    }

    /// Links two products of a local package that both bring `Kit`: one for macOS, the other for
    /// `otherPlatform`.
    private func linkKitForMac(and otherPlatform: String) throws {
        let manifest = """
            let package = Package(
                name: "Kit",
                products: [
                    .library(name: "KitForMac", targets: ["Kit"]), .library(name: "KitForTV", targets: ["Kit"]),
                ],
                targets: [.target(name: "Kit")]
            )
            """
        try project.writePackage(at: "Packages/Kit", manifest: manifest, sources: ["Sources/Kit"])
        project.addPackageReference("../Packages/Kit")
        for (product, platform) in [("KitForMac", "macos"), ("KitForTV", otherPlatform)] {
            let filter = ["platformFilters": [platform]]
            project.link(product, to: "AppTests")
            project.filterProduct(product, of: "AppTests", by: filter)
        }
    }

    /// Links the local package product `Domain` to the test target for `platform` only.
    private func linkDomain(for platform: String) throws {
        let sources = ["Sources/Domain"]
        try project.writePackage(at: "Packages/Domain", manifest: Self.domainManifest, sources: sources)
        project.addPackageReference("../Packages/Domain")
        project.link("Domain", to: "AppTests")
        let filter = ["platformFilter": platform]
        project.filterProduct("Domain", of: "AppTests", by: filter)
    }

    /// Each module the test target tests as `Name: condition`.
    private func conditions() throws -> [String] {
        try project.testedModules().modules.map { module in "\(module.name): \(module.condition ?? "none")" }
    }
}

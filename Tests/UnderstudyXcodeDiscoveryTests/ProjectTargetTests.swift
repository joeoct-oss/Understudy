//
//  ProjectTargetTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudyXcodeDiscovery

/// The project's own targets a test target tests, and the names their modules are imported by.
@Suite("The project's own targets are found by what the test target links and depends on")
struct ProjectTargetTests {
    let project: ProjectOnDisk

    init() throws {
        project = try ProjectOnDisk()
        try project.addTarget("Shop", files: ["Shop/Cart.swift"])
    }

    @Test("A framework the test target links is tested")
    func linkedFrameworkIsTested() throws {
        project.linkTarget("Shop", to: "AppTests")

        let found = try project.moduleList()
        let expected = ["Shop: App/Shop/Cart.swift"]
        #expect(found == expected)
    }

    @Test("The app a test target runs in, which it depends on without linking, is tested")
    func hostAppIsTested() throws {
        project.depend(on: "Shop", from: "AppTests")

        let found = try project.moduleList()
        let expected = ["Shop: App/Shop/Cart.swift"]
        #expect(found == expected)
    }

    @Test("A framework both linked and depended on is one module")
    func linkedAndDependedOnIsOneModule() throws {
        project.linkTarget("Shop", to: "AppTests")
        project.depend(on: "Shop", from: "AppTests")

        let found = try project.moduleList()
        let expected = ["Shop: App/Shop/Cart.swift"]
        #expect(found == expected)
    }

    @Test("A target the test target neither links nor depends on isn't tested, nor is one that builds no product")
    func unrelatedTargetIsLeftOut() throws {
        project.addProductlessTarget("Lint")

        #expect(try project.moduleList().isEmpty)
    }

    @Test("A local package's product only the app links isn't read until the test target links it too")
    func productOnlyTheAppLinksIsLeftOut() throws {
        let manifest =
            "let package = Package(name: \"Domain\", "
            + "products: [.library(name: \"Domain\", targets: [\"Domain\"])], targets: [.target(name: \"Domain\")])"
        try project.writePackage(at: "Domain", manifest: manifest, sources: ["Sources/Domain"])
        let package = project.addPackageReference("../Domain")
        project.depend(on: "Shop", from: "AppTests")
        project.link("Domain", to: "Shop", from: package)

        let throughTheApp = try project.moduleList()
        project.link("Domain", to: "AppTests", from: package)
        let linked = try project.moduleList()

        let shop = "Shop: App/Shop/Cart.swift"
        let onlyShop = [shop]
        #expect(throughTheApp == onlyShop)
        let both = [shop, "Domain: Domain/Sources/Domain/Placeholder.swift"]
        #expect(linked == both)
    }

    @Test(
        "A module has the name its build settings give, made an identifier",
        arguments: [
            (["PRODUCT_NAME": "My Shop"], "My_Shop"),
            (["PRODUCT_NAME": "2Shops"], "_Shops"),
            (["PRODUCT_NAME": "Shop$Two"], "Shop_Two"),
            (["PRODUCT_NAME": "$(TARGET_NAME)-Beta"], "Shop_Beta"),
            (["PRODUCT_NAME": "${TARGET_NAME}-Beta"], "Shop_Beta"),
            (["PRODUCT_NAME": "${TARGET_NAME}$(TARGET_NAME)"], "ShopShop"),
            (["PRODUCT_NAME": "Store", "PRODUCT_MODULE_NAME": "$(PRODUCT_NAME:c99extidentifier)Kit"], "StoreKit"),
            (["PRODUCT_NAME": "2Shops", "PRODUCT_MODULE_NAME": "My$(PRODUCT_NAME:c99extidentifier)"], "My_Shops"),
            (["PRODUCT_NAME": "2Shops", "PRODUCT_MODULE_NAME": "My$(PRODUCT_NAME:rfc1034identifier)"], "My2Shops"),
            (["PRODUCT_NAME": "$(TARGET_NAME:lower)$(TARGET_NAME:upper:identifier)"], "shopSHOP"),
            (["PRODUCT_MODULE_NAME": "Storefront"], "Storefront"),
        ]
    )
    func moduleNameComesFromSettings(settings: [String: String], module: String) throws {
        try project.addTarget("Shop", files: ["Shop/Cart.swift"], settings: [["PRODUCT_NAME": "Released"], settings])
        project.linkTarget("Shop", to: "AppTests")

        let names = try project.testedModules().modules.map(\.name)
        let expected = [module]
        #expect(names == expected)
    }

    @Test("A target takes the project's settings, and its own win")
    func projectSettingsApply() throws {
        try project.addTarget("Vault", files: ["Vault/Lock.swift"], settings: [["PRODUCT_NAME": "Safe"]])
        let settings = ["PRODUCT_NAME": "$(TARGET_NAME)Kit"]
        project.setProjectSettings(settings)
        project.linkTarget("Shop", to: "AppTests")
        project.linkTarget("Vault", to: "AppTests")

        let names = try project.testedModules().modules.map(\.name)
        let expected = ["ShopKit", "Safe"]
        #expect(names == expected)
    }

    @Test(
        "A setting the project file doesn't explain leaves the module with the target's name",
        arguments: ["$(BRAND)", "$(PRODUCT_NAME)", "$(BRAND", "${BRAND}", "$(TARGET_NAME:base)", "$(TARGET_NAME:)Kit"]
    )
    func unknownSettingGivesTheTargetsName(productName: String) throws {
        let settings = [["PRODUCT_NAME": productName]]
        try project.addTarget("Shop", files: ["Shop/Cart.swift"], settings: settings)
        project.linkTarget("Shop", to: "AppTests")

        let names = try project.testedModules().modules.map(\.name)
        let expected = ["Shop"]
        #expect(names == expected)
    }
}

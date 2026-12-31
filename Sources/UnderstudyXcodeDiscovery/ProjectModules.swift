//
//  ProjectModules.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The modules a project file leads to from a test target.
struct ProjectModules {
    /// A module that can't be read.
    struct MissingModule {
        /// The module's name, or its product's when the package doesn't show what the product
        /// holds.
        let name: String
        /// The folder of the package that doesn't show what the product holds.
        let packageFolder: URL?
        /// The platforms the test target links it for. A module with a filter that can't be read is
        /// missing even when its files are found.
        let platforms: LinkedPlatforms
        /// Its Swift files, when they are found.
        let swiftFiles: [URL]

        /// The module or product `name`, in a package at `packageFolder` that hides what it holds.
        init(name: String, packageFolder: URL?, platforms: LinkedPlatforms) {
            self.name = name
            self.packageFolder = packageFolder
            self.platforms = platforms
            swiftFiles = []
        }

        /// `module`, whose files are found but whose filter can't be read.
        init(_ module: XcodeTestedModules.Module) {
            name = module.name
            packageFolder = nil
            platforms = module.platforms
            swiftFiles = module.swiftFiles
        }
    }

    /// The modules of the project's own targets, then those of local packages.
    let modules: [XcodeTestedModules.Module]
    /// The modules of packages on this machine whose files can't be found, and any module linked
    /// with a filter that can't be read.
    let missing: [MissingModule]

    /// The modules `testTarget` tests in `project`, with the Swift files of the project's own
    /// targets from `swiftFiles`.
    init(of testTarget: String, in project: URL, swiftFiles: [String: [URL]]) throws {
        let objects = try ProjectObjects(of: project)
        let targets = ProjectTargets(objects: objects)
        guard let target = targets.target(named: testTarget) else {
            throw XcodeDiscoveryError.unknownTarget(testTarget)
        }
        let packages = LocalPackages(of: objects, in: project.standardizedFileURL.deletingLastPathComponent())
        guard UnderstudyLinks(targets: targets, packages: packages).reachUnderstudy(from: target) else {
            throw XcodeDiscoveryError.missingUnderstudy(target: testTarget)
        }
        let own = targets.targetsTested(by: target).map { tested in
            XcodeTestedModules.Module(
                name: targets.moduleName(of: tested),
                swiftFiles: tested.text("name").flatMap { name in swiftFiles[name] } ?? [],
                platforms: targets.platforms(of: tested, linkedBy: target)
            )
        }
        let products = targets.products(of: target).filter { product in !product.isRemote }
        let found = products.map { product in
            Self.modules(of: product, linkedFor: targets.platforms(of: product, linkedBy: target), in: packages)
        }
        let all = own + found.flatMap(\.modules)
        modules = all.filter { module in !module.platforms.isUnreadable }
        // One with no Swift file has no protocol to lose.
        let unreadable = all.filter { module in module.platforms.isUnreadable && !module.swiftFiles.isEmpty }
            .map(MissingModule.init)
        missing = unreadable + found.flatMap(\.missing)
    }

    /// The modules `product`, linked for `platforms`, brings, those whose files are found and the
    /// others: none for Understudy's own.
    private static func modules(
        of product: PackageProduct,
        linkedFor platforms: LinkedPlatforms,
        in packages: LocalPackages
    ) -> (modules: [XcodeTestedModules.Module], missing: [MissingModule]) {
        let package = packages.package(of: product)
        if package?.isUnderstudy ?? product.isUnderstudys {
            return ([], [])
        }
        guard let contents = package?.contents(ofProduct: product.name) else {
            let name = ModuleName.identifier(product.name)
            return ([], [MissingModule(name: name, packageFolder: package?.folder, platforms: platforms)])
        }
        return (
            contents.modules.map { module in module.linked(for: platforms) },
            contents.missing.map { name in MissingModule(name: name, packageFolder: nil, platforms: platforms) }
        )
    }
}

/// Whether a target can import Understudy. The search is generous, since a wrong "no" would stop a
/// build that works: Understudy linked by anything the test target tests counts, and so does a
/// local package that names it, such as one of test helpers.
struct UnderstudyLinks {
    /// The project's targets.
    let targets: ProjectTargets
    /// The project's local packages.
    let packages: LocalPackages

    /// Whether `target`, or anything it tests, brings the `Understudy` module.
    func reachUnderstudy(from target: ProjectObject) -> Bool {
        // `var` because the walk adds each target it has looked at.
        var visited: Set<String> = []
        return reachUnderstudy(from: target, visited: &visited)
    }

    /// The walk, which looks at each target once however many paths lead to it.
    private func reachUnderstudy(from target: ProjectObject, visited: inout Set<String>) -> Bool {
        guard visited.insert(target.text("name") ?? "").inserted else {
            return false
        }
        if targets.products(of: target).contains(where: bringsUnderstudy) {
            return true
        }
        for tested in targets.targetsTested(by: target) where reachUnderstudy(from: tested, visited: &visited) {
            return true
        }
        return false
    }

    /// Whether `product` is one of Understudy's that brings its module, or comes from a local
    /// package that names Understudy.
    private func bringsUnderstudy(_ product: PackageProduct) -> Bool {
        product.bringsUnderstudy || (packages.package(of: product)?.manifest.names("Understudy") ?? false)
    }
}

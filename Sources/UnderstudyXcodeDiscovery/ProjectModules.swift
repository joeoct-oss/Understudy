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
    /// A product whose files can't be found.
    struct MissingProduct {
        /// The product's name.
        let name: String
        /// The folder of the package it comes from, when that much is known.
        let packageFolder: URL?
    }

    /// The modules of the project's own targets, then those of local packages.
    let modules: [XcodeTestedModules.Module]
    /// The products from packages on this machine whose files can't be found.
    let missing: [MissingProduct]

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
                swiftFiles: tested.text("name").flatMap { name in swiftFiles[name] } ?? []
            )
        }
        let products = targets.products(of: target).filter { product in !product.isRemote }
        let found = products.map { product in
            (product, packages.package(of: product), Self.modules(of: product, in: packages))
        }
        modules = own + found.flatMap { _, _, modules in modules ?? [] }
        missing = found.filter { _, _, modules in modules == nil }.map { product, package, _ in
            MissingProduct(name: product.name, packageFolder: package?.folder)
        }
    }

    /// The modules `product` brings: none for Understudy's own, and nil when its files can't be
    /// found.
    private static func modules(
        of product: PackageProduct,
        in packages: LocalPackages
    ) -> [XcodeTestedModules.Module]? {
        guard let package = packages.package(of: product) else {
            return product.isUnderstudys ? [] : nil
        }
        return package.isUnderstudy ? [] : package.modules(ofProduct: product.name)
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

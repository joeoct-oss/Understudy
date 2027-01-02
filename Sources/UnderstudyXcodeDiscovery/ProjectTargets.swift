//
//  ProjectTargets.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// What a project file says about its targets: which of them a test target tests, and which
/// package products each links.
struct ProjectTargets {
    /// The project file's objects.
    let objects: ProjectObjects

    /// The target named `name`.
    func target(named name: String) -> ProjectObject? {
        objects.targets.first { target in target.text("name") == name }
    }

    /// The targets `target` tests, each once: those whose product it links, and those it depends
    /// on, which is how a test target reaches the app it runs in.
    func targetsTested(by target: ProjectObject) -> [ProjectObject] {
        let linked = Set(linkedFiles(of: target))
        let dependencies = objects.all(target.list("dependencies"))
        let dependedOn = Set(dependencies.compactMap { dependency in dependency.text("target") })
        let dependedOnNames = Set(objects.all(Array(dependedOn)).compactMap { found in found.text("name") })
        return objects.targets.filter { candidate in
            let isLinked = candidate.text("productReference").map(linked.contains) ?? false
            let isDependedOn = candidate.text("name").map(dependedOnNames.contains) ?? false
            return isLinked || isDependedOn
        }
    }

    /// The platforms `target` links `tested` for. A target it only depends on, such as the app the
    /// tests run in, has its filter on the dependency.
    func platforms(of tested: ProjectObject, linkedBy target: ProjectObject) -> LinkedPlatforms {
        let links = objects.all(frameworkEntries(of: target)).filter { entry in
            entry.text("fileRef").map { file in file == tested.text("productReference") } ?? false
        }
        let dependencies = objects.all(target.list("dependencies")).filter { dependency in
            objects.object(dependency.text("target"))?.text("name") == tested.text("name")
        }
        return LinkedPlatforms(ofAny: (links.isEmpty ? dependencies : links).map(LinkedPlatforms.init(of:)))
    }

    /// The platforms `target` links `product` for.
    func platforms(of product: PackageProduct, linkedBy target: ProjectObject) -> LinkedPlatforms {
        let links = objects.all(frameworkEntries(of: target)).filter { entry in
            objects.object(entry.text("productRef"))?.text("productName") == product.name
        }
        return LinkedPlatforms(ofAny: links.map(LinkedPlatforms.init(of:)))
    }

    /// The package products `target` links, in order, each once. A build plugin the target runs
    /// isn't among them: the project file lists it as a dependency.
    func products(of target: ProjectObject) -> [PackageProduct] {
        let linked = objects.all(frameworkEntries(of: target)).compactMap { entry in entry.text("productRef") }
        return objects.all(target.list("packageProductDependencies") + linked)
            .compactMap(product)
            .reduce(into: [PackageProduct]()) { found, product in
                if !found.contains(where: { earlier in earlier.name == product.name }) {
                    found.append(product)
                }
            }
    }

    /// The name `target`'s module is imported by, from its build settings, or from its own name
    /// when a setting comes from somewhere the project file doesn't show, such as an `.xcconfig`.
    func moduleName(of target: ProjectObject) -> String {
        let name = target.text("name") ?? ""
        let settings = objects.projectSettings.merging(objects.settings(of: target)) { _, own in own }
        return ModuleName(target: name, settings: settings).value
    }

    /// The package product `dependency` names, or none when it names nothing.
    private func product(_ dependency: ProjectObject) -> PackageProduct? {
        dependency.text("productName").map { name in
            PackageProduct(name: name, package: objects.object(dependency.text("package")))
        }
    }

    /// The files `target` links, by id.
    private func linkedFiles(of target: ProjectObject) -> [String] {
        objects.all(frameworkEntries(of: target)).compactMap { entry in entry.text("fileRef") }
    }

    /// The entries of `target`'s link phases, by id.
    private func frameworkEntries(of target: ProjectObject) -> [String] {
        objects.all(target.list("buildPhases"))
            .filter { phase in phase.kind == "PBXFrameworksBuildPhase" }
            .flatMap { phase in phase.list("files") }
    }
}

/// A product of a package that a target links.
struct PackageProduct {
    /// The product's name.
    let name: String
    /// The package the project file says it comes from. It names none for most local packages.
    let package: ProjectObject?

    /// Whether the product comes from a remote package, whose protocols get no spies.
    var isRemote: Bool {
        package?.kind == "XCRemoteSwiftPackageReference"
    }

    /// Whether the product is one of Understudy's own, by its name.
    var isUnderstudys: Bool {
        bringsUnderstudy || name == "UnderstudySamples"
    }

    /// Whether the product brings the `Understudy` module, by its name.
    var bringsUnderstudy: Bool {
        name == "Understudy" || name == "UnderstudyHTTP"
    }
}

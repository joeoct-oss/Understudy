//
//  TestedModules.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackagePlugin

/// The modules a test target tests: the Swift library modules it depends on directly, from its
/// own package or from a local package. Remote packages are skipped by where they come from,
/// whatever their name, and so is the package the plugin comes from.
struct TestedModules {
    /// The modules, each once, in the order the test target lists them.
    let modules: [SwiftSourceModuleTarget]
    /// The executable targets the test target depends on, each once. The plugin writes no spies for
    /// them.
    let executables: [SwiftSourceModuleTarget]

    /// The modules `testTarget` tests, in `package`.
    init(of testTarget: SwiftSourceModuleTarget, in package: Package) {
        let localProducts = Set(
            package.dependencies
                .map(\.package)
                .filter { dependency in dependency.isLocal && !dependency.providesSpiesPlugin }
                .flatMap(\.products)
                .map(\.id)
        )
        let candidates = testTarget.dependencies.flatMap { dependency in
            Self.targets(of: dependency, localProducts: localProducts)
        }
        let targets =
            candidates
            .compactMap { candidate in candidate as? SwiftSourceModuleTarget }
            .reduce(into: [SwiftSourceModuleTarget]()) { found, target in
                if !found.contains(where: { earlier in earlier.id == target.id }) {
                    found.append(target)
                }
            }
        modules = targets.filter { target in target.kind == .generic && target.id != testTarget.id }
        executables = targets.filter { target in target.kind == .executable }
    }

    /// The targets `dependency` brings: the target itself, or a local product's targets.
    private static func targets(of dependency: TargetDependency, localProducts: Set<Product.ID>) -> [any Target] {
        if case .product(let product) = dependency, !localProducts.contains(product.id) {
            return []
        }
        return dependency.targets
    }
}

extension Package {
    /// Whether the package is on this machine: the root package or a local one, not a remote one.
    var isLocal: Bool {
        if case .root = origin {
            return true
        }
        if case .local = origin {
            return true
        }
        return false
    }

    /// Whether this is the package the plugin comes from, whose own modules hold no marked
    /// protocols.
    var providesSpiesPlugin: Bool {
        targets.contains { target in target.name == "understudy-spies" }
    }
}

extension TargetDependency {
    /// The target this dependency names, when it names one rather than a product.
    var target: (any Target)? {
        guard case .target(let target) = self else {
            return nil
        }
        return target
    }

    /// The targets this dependency brings: the target, or the product's targets.
    var targets: [any Target] {
        guard case .product(let product) = self else {
            return target.map { target in [target] } ?? []
        }
        return product.targets
    }
}

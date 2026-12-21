//
//  UnderstudyDependency.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackagePlugin

extension SwiftSourceModuleTarget {
    /// Whether the test target depends on Understudy, which the spies use, so a missing one is
    /// said once by the plugin instead of as "no such module" in every spy file.
    func dependsOnUnderstudy(in package: Package) -> Bool {
        #if compiler(>=6.1)
            reachesUnderstudy
        #else
            // Swift 6.0 gives a plugin the wrong name and targets for a product of the package the
            // plugin comes from, so there any product of that package counts.
            reachesUnderstudy || dependsOnProduct(of: package.dependencies.map(\.package).filter(\.providesSpiesPlugin))
        #endif
    }

    /// Whether the target depends directly on a product of one of `packages`.
    private func dependsOnProduct(of packages: [Package]) -> Bool {
        let products = Set(packages.flatMap(\.products).map(\.id))
        return dependencies.contains { dependency in
            guard case .product(let product) = dependency else {
                return false
            }
            return products.contains(product.id)
        }
    }
}

extension Target {
    /// Whether the target depends on the `Understudy` module, directly, through a product or
    /// through another target. Walked by hand: before Swift 6.1, `recursiveTargetDependencies`
    /// leaves out the targets a product brings.
    var reachesUnderstudy: Bool {
        dependencies.flatMap(\.targets).contains { target in target.name == "Understudy" || target.reachesUnderstudy }
    }
}

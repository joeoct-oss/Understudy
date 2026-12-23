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
            let noProducts: Set<Product.ID> = []
            return reachesUnderstudy(throughAnyOf: noProducts)
        #else
            // Swift 6.0 gives a plugin the wrong name and targets for a product of the package the
            // plugin comes from, so there any product of that package counts, at any depth.
            let spiesPackages = package.dependencies.map(\.package).filter(\.providesSpiesPlugin)
            return reachesUnderstudy(throughAnyOf: Set(spiesPackages.flatMap(\.products).map(\.id)))
        #endif
    }
}

extension Target {
    /// Whether the target depends on the `Understudy` module, directly, through a product or
    /// through another target, or on any product in `products`. Walked by hand: before Swift 6.1,
    /// `recursiveTargetDependencies` leaves out the targets a product brings.
    func reachesUnderstudy(throughAnyOf products: Set<Product.ID>) -> Bool {
        // `var` because the walk adds each target it has looked at.
        var visited: Set<Target.ID> = []
        return reachesUnderstudy(throughAnyOf: products, visited: &visited)
    }

    /// The walk, which looks at each target once however many paths lead to it.
    private func reachesUnderstudy(throughAnyOf products: Set<Product.ID>, visited: inout Set<Target.ID>) -> Bool {
        guard visited.insert(id).inserted else {
            return false
        }
        for dependency in dependencies {
            if case .product(let product) = dependency, products.contains(product.id) {
                return true
            }
            for target in dependency.targets
            where target.name == "Understudy" || target.reachesUnderstudy(throughAnyOf: products, visited: &visited) {
                return true
            }
        }
        return false
    }
}

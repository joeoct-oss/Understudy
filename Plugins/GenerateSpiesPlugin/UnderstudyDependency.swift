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
        dependencies.contains { dependency in
            if case .product(let product) = dependency, products.contains(product.id) {
                return true
            }
            return dependency.targets.contains { target in
                target.name == "Understudy" || target.reachesUnderstudy(throughAnyOf: products)
            }
        }
    }
}

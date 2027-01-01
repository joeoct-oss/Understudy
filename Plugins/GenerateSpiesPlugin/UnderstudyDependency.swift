//
//  UnderstudyDependency.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackagePlugin

extension Target {
    /// Whether the target depends on the `Understudy` module, directly, through a product or
    /// through another target. The spies use it, so a missing one is said once by the plugin
    /// instead of as "no such module" in every spy file.
    func dependsOnUnderstudy() -> Bool {
        recursiveTargetDependencies.contains { target in target.name == "Understudy" }
    }
}

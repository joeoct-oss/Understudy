// swift-tools-version: 6.0
//
//  Package.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackageDescription

// Measures what Understudy costs at run time: spy calls, waits, the test clock and the traits.
// A package of its own that depends on Understudy by path, so no project that depends on
// Understudy resolves or builds it. Its benchmarks are tests, so the traits can run inside a real
// test, and they are built in debug, as a project builds its tests. `scripts/benchmark.sh` runs
// them and prints the table; run alone, each prints its own lines.
let package = Package(
    name: "UnderstudyBenchmarks",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(name: "Understudy", path: "..")
    ],
    targets: [
        .testTarget(
            name: "Benchmarks",
            dependencies: [
                .product(name: "Understudy", package: "Understudy")
            ],
            swiftSettings: compilerChecks
        )
    ],
    swiftLanguageModes: [.v6]
)

/// Checks the compiler makes on every target, as in the package's own Package.swift, so a file
/// that builds there builds here too.
/// - `ExistentialAny`: an existential is written `any Protocol`.
/// - `MemberImportVisibility`, from Swift 6.1: a file imports the module whose members it uses,
///   instead of seeing them through another file's import.
var compilerChecks: [SwiftSetting] {
    // `var` because Swift 6.1 and later add a feature below.
    var settings: [SwiftSetting] = [.enableUpcomingFeature("ExistentialAny")]
    // Swift 6.0 doesn't know the feature, and Swift 6.0 must still build the package.
    #if compiler(>=6.1)
        settings.append(.enableUpcomingFeature("MemberImportVisibility"))
    #endif
    return settings
}

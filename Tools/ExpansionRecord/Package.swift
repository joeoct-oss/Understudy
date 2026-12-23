// swift-tools-version: 6.0
//
//  Package.swift
//  ExpansionRecord
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackageDescription

// Prints what Understudy's macros write. A package of its own, so no project that depends on
// Understudy builds it. `scripts/compare-expansions.sh` copies it to a scratch folder, adds the
// macro sources and the spy writer of the commit it records under `Sources/`, without the compiler
// plugins' entry points, and builds them as plain libraries, because a macro target can't be linked
// into a tool.
let package = Package(
    name: "ExpansionRecord",
    platforms: [.macOS(.v10_15)],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax", "602.0.0"..<"700.0.0")
    ],
    targets: [
        .target(name: "UnderstudySpyWriting", dependencies: macroDependencies, swiftSettings: compilerChecks),
        .target(
            name: "UnderstudyMacros",
            dependencies: ["UnderstudySpyWriting"] + macroDependencies,
            swiftSettings: compilerChecks
        ),
        .target(name: "UnderstudySamplesMacros", dependencies: macroDependencies, swiftSettings: compilerChecks),
        .executableTarget(
            name: "ExpansionRecord",
            dependencies: [
                "UnderstudyMacros",
                "UnderstudySamplesMacros",
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
            ] + macroDependencies,
            swiftSettings: compilerChecks
        ),
    ],
    swiftLanguageModes: [.v6]
)

/// The swift-syntax libraries the macros are built on.
var macroDependencies: [Target.Dependency] {
    [
        .product(name: "SwiftDiagnostics", package: "swift-syntax"),
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
        .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
    ]
}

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

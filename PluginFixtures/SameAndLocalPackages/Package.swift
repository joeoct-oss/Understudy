// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// The spy plugin on a test target that tests a target of its own package, Domain, and a local
// package's module, Profiles, neither of which depends on Understudy, and Domain-Core, whose
// module name, Domain_Core, differs from its target name. The test target also lists
// a remote package's module, SwiftSyntax, which the plugin must not read, and reaches Profiles
// through two products, which must give its spies once. A second test target, PlainTests, tests no
// module, so the plugin writes nothing for it.
import PackageDescription

let package = Package(
    name: "SameAndLocalPackages",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [
        .package(name: "Understudy", path: "../.."),
        .package(path: "Packages/Profiles"),
        .package(url: "https://github.com/swiftlang/swift-syntax", "602.0.0"..<"700.0.0"),
    ],
    targets: [
        .target(name: "Domain", dependencies: [.product(name: "Profiles", package: "Profiles")]),
        .target(name: "Domain-Core"),
        .testTarget(
            name: "DomainTests",
            dependencies: [
                "Domain",
                "Domain-Core",
                .product(name: "Profiles", package: "Profiles"),
                .product(name: "ProfilesKit", package: "Profiles"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "Understudy", package: "Understudy"),
            ],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
        .testTarget(
            name: "PlainTests",
            dependencies: [.product(name: "Understudy", package: "Understudy")],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
    ]
)

// swift-tools-version: 6.2
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A test target that depends on two executable targets and a library. The plugin reads no
// executable target, so it warns about the one with a marked protocol, says nothing about the
// other, and the build goes on (scripts/test-plugin-fixtures.sh checks it).
import PackageDescription

let package = Package(
    name: "ExecutableTarget",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        .target(name: "Domain"),
        .executableTarget(name: "Exporter"),
        .executableTarget(name: "Importer"),
        .testTarget(
            name: "ToolTests",
            dependencies: [
                "Domain", "Exporter", "Importer", .product(name: "Understudy", package: "Understudy"),
            ],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
    ]
)

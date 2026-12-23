// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// The spies follow the tested module with no clean build: scripts/test-plugin-fixtures.sh adds a
// requirement, adds a file and removes it between builds, and checks which commands ran.
import PackageDescription

let package = Package(
    name: "Regeneration",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        .target(name: "Domain"),
        .testTarget(
            name: "DomainTests",
            dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
    ]
)

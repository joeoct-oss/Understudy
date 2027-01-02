// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A target written in C that runs the plugin, which stops the build and says that such a target
// can't hold spies (scripts/test-plugin-fixtures.sh checks the message).
import PackageDescription

let package = Package(
    name: "NotSwiftTarget",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        .target(name: "Domain"),
        .target(
            name: "Bridge",
            dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
    ]
)

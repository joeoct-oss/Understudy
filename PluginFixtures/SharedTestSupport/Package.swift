// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// One home for a module's spies: a test-support target runs the spy plugin, and two test targets
// use its public spies.
import PackageDescription

let package = Package(
    name: "SharedTestSupport",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        .target(name: "Domain"),
        .target(
            name: "TestSupport",
            dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
        .testTarget(name: "CheckoutTests", dependencies: ["Domain", "TestSupport"]),
        .testTarget(name: "ReceiptTests", dependencies: ["Domain", "TestSupport"]),
    ]
)

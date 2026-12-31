// swift-tools-version: 6.2
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A test target with the upcoming features that Xcode's Approachable Concurrency setting turns
// on and Swift 6 mode doesn't have: the spies the plugin writes, a static requirement's
// included, build and work there.
import PackageDescription

let package = Package(
    name: "ApproachableConcurrencyTests",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        .target(name: "Domain"),
        .testTarget(
            name: "DomainTests",
            dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
            ],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
    ]
)

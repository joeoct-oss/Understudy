// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A spy another build plugin writes in the test target, before GenerateSpiesPlugin runs: the
// plugin counts it as the test target's own and writes no second one.
import PackageDescription

let package = Package(
    name: "EarlierPluginSpy",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        .target(name: "Inventory"),
        .plugin(name: "WriteStoreSpy", capability: .buildTool()),
        .testTarget(
            name: "InventoryTests",
            dependencies: ["Inventory", .product(name: "Understudy", package: "Understudy")],
            plugins: [
                .plugin(name: "WriteStoreSpy"),
                .plugin(name: "GenerateSpiesPlugin", package: "Understudy"),
            ]
        ),
    ]
)

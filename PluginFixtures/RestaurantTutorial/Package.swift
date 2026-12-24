// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// The package of the "Spies for another module" tutorial. The examples check compares its files
// with the tutorial's steps, so the tutorial's code is the code tested here.
import PackageDescription

let package = Package(
    name: "Restaurant",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [
        .package(name: "Understudy", path: "../..")
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "Restaurant", dependencies: ["Domain"]),
        .testTarget(
            name: "RestaurantTests",
            dependencies: [
                "Domain",
                "Restaurant",
                .product(
                    name: "Understudy",
                    package: "Understudy"
                ),
            ],
            plugins: [
                .plugin(
                    name: "GenerateSpiesPlugin",
                    package: "Understudy"
                )
            ]
        ),
    ]
)

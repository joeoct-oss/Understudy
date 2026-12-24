// swift-tools-version: 6.0
//
//  other-modules-04-package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackageDescription

let package = Package(
    name: "Restaurant",
    platforms: [.iOS(.v16), .macOS(.v13)],
    dependencies: [
        .package(
            url: "https://github.com/joeoct-oss/Understudy",
            from: "1.7.0"
        )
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

// swift-tools-version: 6.0
//
//  sample-values-01-package.swift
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
            from: "1.6.0"
        )
    ],
    targets: [
        .target(
            name: "Restaurant",
            dependencies: [
                .product(
                    name: "UnderstudySamples",
                    package: "Understudy"
                )
            ]
        ),
        .testTarget(
            name: "RestaurantTests",
            dependencies: [
                "Restaurant",
                .product(
                    name: "Understudy",
                    package: "Understudy"
                ),
            ]
        ),
    ]
)

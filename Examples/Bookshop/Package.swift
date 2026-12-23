// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackageDescription

// A small bookshop app's logic and its tests, written the way a project that uses Understudy
// writes them. CI builds it against this checkout. A project of your own names the release:
// `.package(url: "https://github.com/joeoct-oss/Understudy", from: "1.6.0")`.
let package = Package(
    name: "Bookshop",
    platforms: [.iOS(.v16), .macOS(.v13)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        // The app's own code. It takes only the sample values, which a release build leaves out.
        .target(
            name: "Bookshop",
            dependencies: [
                .product(name: "UnderstudySamples", package: "Understudy")
            ]
        ),
        .testTarget(
            name: "BookshopTests",
            dependencies: [
                "Bookshop",
                .product(name: "Understudy", package: "Understudy"),
                .product(name: "UnderstudyHTTP", package: "Understudy"),
            ],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)

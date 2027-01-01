// swift-tools-version: 6.2
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2027 Yousef Mohamed. MIT License.
//

// Tests that must fail. Each has a problem Understudy finds, in an XCTest test or in a Swift
// Testing one, and scripts/test-xctest-reports.sh checks that it was reported, once. They are a
// package of their own because XCTest on Linux has no way to expect a failure, so they can't sit
// among the package's own tests. CI runs them with the package's Package.resolved.
import PackageDescription

let package = Package(
    name: "XCTestReports",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(name: "Understudy", path: "..")],
    targets: [
        .testTarget(
            name: "ReportsTests",
            dependencies: [
                .product(name: "Understudy", package: "Understudy"),
                .product(name: "UnderstudyHTTP", package: "Understudy"),
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)

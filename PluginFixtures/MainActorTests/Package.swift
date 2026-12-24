// swift-tools-version: 6.2
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A test target whose code is isolated to the main actor by default (Swift 6.2): the spies it
// gets are nonisolated, so they still conform to the module's nonisolated protocols.
import PackageDescription

let package = Package(
    name: "MainActorTests",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(name: "Understudy", path: "../..")],
    targets: [
        .target(name: "Domain"),
        .testTarget(
            name: "DomainTests",
            dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
            swiftSettings: [.defaultIsolation(MainActor.self)],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
    ]
)

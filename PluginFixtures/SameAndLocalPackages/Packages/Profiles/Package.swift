// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A local package whose module marks a protocol, with no Understudy dependency. Two of its
// products bring the one module. ProfileNames is in no product, and the marked protocol's file
// imports it with an attribute the spy's file must not copy.
import PackageDescription

let package = Package(
    name: "Profiles",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    products: [
        .library(name: "Profiles", targets: ["Profiles"]), .library(name: "ProfilesKit", targets: ["Profiles"]),
    ],
    targets: [.target(name: "Profiles", dependencies: ["ProfileNames"]), .target(name: "ProfileNames")]
)

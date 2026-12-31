// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// A local package of the sample app. It has no Understudy dependency: the test target's plugin
// reads the protocol it marks.
import PackageDescription

let package = Package(
    name: "Domain",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "Domain", targets: ["Domain"])],
    targets: [.target(name: "Domain")]
)

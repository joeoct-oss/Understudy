// swift-tools-version: 6.0
//
//  Package.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackageDescription

// The package's own tests, and a few of doubles those settings broke, built as a project with
// Xcode's Approachable Concurrency setting would build them. Each upcoming feature that setting
// turns on changes what the code the macros write means, so this proves the doubles build and
// behave the same there. Understudy itself builds without the features, as it does in any
// project. The test folders are links to the package's own, except ApproachableConcurrencyTests,
// which only builds here. A package can't hold one test target in two language modes, so the
// manifest reads the mode from an environment variable, and CI tests the package once in each,
// with the package's Package.resolved (the "Approachable Concurrency" steps):
//
//     UNDERSTUDY_LANGUAGE_MODE=5 swift test --package-path ApproachableConcurrency
let package = Package(
    name: "ApproachableConcurrency",
    // The package's own platforms, so the tests build on a Mac too. CI builds it on Linux only.
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
        .tvOS(.v16),
        .watchOS(.v9),
        .visionOS(.v1),
    ],
    dependencies: [.package(name: "Understudy", path: "..")],
    targets: [
        .testTarget(
            name: "ApproachableConcurrencyTests",
            dependencies: [.product(name: "Understudy", package: "Understudy")],
            swiftSettings: compilerChecks + approachableConcurrency
        ),
        .testTarget(
            name: "UnderstudyTests",
            dependencies: [
                .product(name: "Understudy", package: "Understudy"),
                .product(name: "UnderstudyHTTP", package: "Understudy"),
                .product(name: "UnderstudySamples", package: "Understudy"),
            ],
            resources: [.copy("JSONFixtures")],
            swiftSettings: compilerChecks + approachableConcurrency
        ),
        .testTarget(
            name: "UnderstudySamplesTests",
            dependencies: [.product(name: "UnderstudySamples", package: "Understudy")],
            swiftSettings: compilerChecks + approachableConcurrency
        ),
    ],
    swiftLanguageModes: [isInSwift5Mode ? .v5 : .v6]
)

/// Whether the tests build in Swift 5 mode, when `UNDERSTUDY_LANGUAGE_MODE` is `5`, and not in
/// Swift 6 mode.
var isInSwift5Mode: Bool {
    Context.environment["UNDERSTUDY_LANGUAGE_MODE"] == "5"
}

/// The upcoming features Approachable Concurrency turns on. Swift 6 mode already has the last
/// three, and warns about a feature it has, so only Swift 5 mode names them.
/// - `NonisolatedNonsendingByDefault`: a `nonisolated async` function runs on its caller's actor.
/// - `InferIsolatedConformances`: a global-actor type's conformances belong to that actor.
/// - `DisableOutwardActorInference`: a property wrapper gives its type no actor.
/// - `GlobalActorIsolatedTypesUsability`: a global-actor type's `Sendable` properties and closures
///   need fewer annotations.
/// - `InferSendableFromCaptures`: a method or key path is `Sendable` when what it captures is.
var approachableConcurrency: [SwiftSetting] {
    let inBothModes: [SwiftSetting] = [
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]
    guard isInSwift5Mode else {
        return inBothModes
    }
    return inBothModes + [
        .enableUpcomingFeature("DisableOutwardActorInference"),
        .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
        .enableUpcomingFeature("InferSendableFromCaptures"),
    ]
}

/// Checks the compiler makes on every target, as in the package's own Package.swift, so a file
/// that builds there builds here too. Swift 5 mode also gets complete concurrency checking, which
/// Swift 6 mode has.
var compilerChecks: [SwiftSetting] {
    let inBothModes: [SwiftSetting] = [
        .enableUpcomingFeature("ExistentialAny"), .enableUpcomingFeature("MemberImportVisibility"),
    ]
    return isInSwift5Mode ? inBothModes + [.enableUpcomingFeature("StrictConcurrency")] : inBothModes
}

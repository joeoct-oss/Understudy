// swift-tools-version: 6.2
import PackageDescription

// The package's own tests, built for iOS, tvOS, watchOS and visionOS. The code the macros write
// compiles in the user's test target, for the user's platform and its lowest version, so this
// proves it builds there with Apple's toolchain. The macro tests stay out: they import the macro
// targets, which Xcode builds for the Mac only. The test folders are links to the package's own,
// so there is one copy of each test. The platforms are the package's own, from its Package.swift:
// a change there changes them here in the same pull request. CI builds it with the package's
// Package.resolved (.github/workflows/apple.yml).
let package = Package(
    name: "ApplePlatforms",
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
            name: "UnderstudyTests",
            dependencies: [
                .product(name: "Understudy", package: "Understudy"),
                .product(name: "UnderstudyHTTP", package: "Understudy"),
                .product(name: "UnderstudySamples", package: "Understudy"),
            ],
            resources: [.copy("JSONFixtures")],
            swiftSettings: compilerChecks
        ),
        .testTarget(
            name: "UnderstudySamplesTests",
            dependencies: [.product(name: "UnderstudySamples", package: "Understudy")],
            swiftSettings: compilerChecks
        ),
        .testTarget(
            name: "UnderstudyHTTPTests",
            dependencies: [
                .product(name: "UnderstudyHTTP", package: "Understudy"),
                .product(name: "Understudy", package: "Understudy"),
            ],
            resources: [.copy("JSONFixtures")],
            swiftSettings: compilerChecks
        ),
        .testTarget(
            name: "UnderstudyXCTests",
            dependencies: [
                .product(name: "Understudy", package: "Understudy"),
                .product(name: "UnderstudyHTTP", package: "Understudy"),
            ],
            resources: [.copy("JSONFixtures")],
            swiftSettings: compilerChecks
        ),
    ],
    swiftLanguageModes: [.v6]
)

/// Checks the compiler makes on every target, as in the package's own Package.swift, so a file
/// that builds there builds here too.
/// - `ExistentialAny`: an existential is written `any Protocol`.
/// - `MemberImportVisibility`: a file imports the module whose members it uses,
///   instead of seeing them through another file's import.
var compilerChecks: [SwiftSetting] {
    [
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("MemberImportVisibility"),
    ]
}

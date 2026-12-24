// swift-tools-version: 6.0
import PackageDescription

// The package's own tests, built as a project in Swift 5 language mode would build them. The code
// the macros write compiles in the language mode of the target that uses them, so this proves it
// builds and behaves the same in a Swift 5 mode project. Understudy itself builds in Swift 6 mode,
// as it does in any project. The test folders are links to the package's own, so there is one copy
// of each test. CI runs it with the package's Package.resolved (the "Swift 5 language mode" job).
let package = Package(
    name: "Swift5Mode",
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
    ],
    swiftLanguageModes: [.v5]
)

/// Checks the compiler makes on every target, as in the package's own Package.swift, so a file
/// that builds there builds here too, plus complete concurrency checking, which Swift 5 mode
/// leaves off: the code the macros write must stay clean for a Swift 5 mode project that turns it
/// on.
/// - `ExistentialAny`: an existential is written `any Protocol`.
/// - `MemberImportVisibility`, from Swift 6.1: a file imports the module whose members it uses,
///   instead of seeing them through another file's import.
/// - `StrictConcurrency`: complete concurrency checking, as Swift 6 mode has.
var compilerChecks: [SwiftSetting] {
    // `var` because Swift 6.1 and later add a feature below.
    var settings: [SwiftSetting] = [
        .enableUpcomingFeature("ExistentialAny"), .enableUpcomingFeature("StrictConcurrency"),
    ]
    // Swift 6.0 doesn't know the feature, and Swift 6.0 must still build the package.
    #if compiler(>=6.1)
        settings.append(.enableUpcomingFeature("MemberImportVisibility"))
    #endif
    return settings
}

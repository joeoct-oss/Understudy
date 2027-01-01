// swift-tools-version: 6.2
import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "Understudy",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
        .tvOS(.v16),
        .watchOS(.v9),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "Understudy", targets: ["Understudy"]),
        .library(name: "UnderstudySamples", targets: ["UnderstudySamples"]),
        .library(name: "UnderstudyHTTP", targets: ["UnderstudyHTTP"]),
        .plugin(name: "GenerateSpiesPlugin", targets: ["GenerateSpiesPlugin"]),
    ],
    dependencies: [
        // The macros are built on swift-syntax, from 602: 600 lacks the generic parameter
        // specifier the macros read, and 601 reports a misplaced `@SpiedProperty` differently.
        .package(url: "https://github.com/swiftlang/swift-syntax", "602.0.0"..<"700.0.0")
    ],
    targets: [
        // Writes test doubles from the requirements they are given: the code behind the spy
        // macros. Not a product, so it stays out of the public API.
        .target(
            name: "UnderstudySpyWriting",
            dependencies: [
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ],
            swiftSettings: compilerChecks
        ),
        // The spy macros as the compiler finds them, by module and type name. Each hands its
        // expansion to `UnderstudySpyWriting`.
        .macro(
            name: "UnderstudyMacros",
            dependencies: [
                "UnderstudySpyWriting",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ],
            swiftSettings: compilerChecks
        ),
        // The commands of `understudy-spies`: they read a module's files, write its spies with
        // `UnderstudySpyWriting` and check the modules together. Not a product either.
        .target(
            name: "UnderstudySpiesTool",
            dependencies: ["UnderstudySpyWriting"],
            swiftSettings: compilerChecks
        ),
        // Writes, in a test target's build, the spies of protocols marked `// understudy:spy` in
        // the modules it tests. A thin entry point over `UnderstudySpiesTool`.
        .executableTarget(
            name: "understudy-spies",
            dependencies: ["UnderstudySpiesTool"],
            swiftSettings: compilerChecks
        ),
        // Finds the modules a test target tests in an Xcode project, and names the files the spy
        // plugin writes: all of the plugin that calls no plugin API. `GenerateSpiesPlugin` can't
        // link a library, so it compiles this folder itself, through a link; the target is here
        // for its tests.
        .target(name: "UnderstudyXcodeDiscovery", swiftSettings: compilerChecks),
        // Its sample projects are copied with their folders, to be read as a project on disk is.
        .testTarget(
            name: "UnderstudyXcodeDiscoveryTests",
            dependencies: ["UnderstudyXcodeDiscovery"],
            resources: [.copy("Samples")],
            swiftSettings: compilerChecks
        ),
        .plugin(
            name: "GenerateSpiesPlugin",
            capability: .buildTool(),
            dependencies: ["understudy-spies"]
        ),
        .testTarget(
            name: "UnderstudySpyWritingTests",
            dependencies: [
                "UnderstudySpyWriting",
                "UnderstudyMacros",
                "UnderstudySpiesTool",
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ],
            swiftSettings: compilerChecks
        ),
        // The spies the generated doubles call, and the macros' declarations.
        .target(name: "Understudy", dependencies: ["UnderstudyMacros"], swiftSettings: compilerChecks),
        // Its JSON files are copied with their folders, for the `Fixture` tests. It takes
        // `UnderstudyHTTP` and `UnderstudySamples` too, for the guide and tutorial examples that
        // serve requests or build sample values.
        .testTarget(
            name: "UnderstudyTests",
            dependencies: ["Understudy", "UnderstudyHTTP", "UnderstudySamples"],
            resources: [.copy("JSONFixtures")],
            swiftSettings: compilerChecks
        ),
        .testTarget(
            name: "UnderstudyMacrosTests",
            dependencies: [
                "UnderstudyMacros",
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ],
            swiftSettings: compilerChecks
        ),
        // Writes `sample(...)` for structs and `sample()` for enums. Knows nothing about spies.
        .macro(
            name: "UnderstudySamplesMacros",
            dependencies: [
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ],
            swiftSettings: compilerChecks
        ),
        // The `@Sample` macro's declarations, for app targets as well as test targets.
        .target(name: "UnderstudySamples", dependencies: ["UnderstudySamplesMacros"], swiftSettings: compilerChecks),
        .testTarget(name: "UnderstudySamplesTests", dependencies: ["UnderstudySamples"], swiftSettings: compilerChecks),
        .testTarget(
            name: "UnderstudySamplesMacrosTests",
            dependencies: [
                "UnderstudySamplesMacros",
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ],
            swiftSettings: compilerChecks
        ),
        // Uses every public macro with every label it has, so one that is renamed or removed stops
        // the build: the comparison of the public API with the latest release sees no macro.
        .testTarget(
            name: "UnderstudyPublicMacrosTests",
            dependencies: [
                "Understudy",
                "UnderstudySamples",
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
            ],
            swiftSettings: compilerChecks
        ),
        // A stub server per test for code that talks to `URLSession`, whose routes are spies. No
        // macros; only this target imports networking.
        .target(name: "UnderstudyHTTP", dependencies: ["Understudy"], swiftSettings: compilerChecks),
        // Its JSON files are copied with their folders, for the fixture response tests.
        .testTarget(
            name: "UnderstudyHTTPTests",
            dependencies: ["UnderstudyHTTP", "Understudy"],
            resources: [.copy("JSONFixtures")],
            swiftSettings: compilerChecks
        ),
        // XCTest tests that use each part of the package, as a project with XCTest tests does. What
        // they see of a problem is checked by scripts/test-xctest-reports.sh.
        .testTarget(
            name: "UnderstudyXCTests",
            dependencies: ["Understudy", "UnderstudyHTTP"],
            resources: [.copy("JSONFixtures")],
            swiftSettings: compilerChecks
        ),
    ],
    swiftLanguageModes: [.v6]
)

/// Checks the compiler makes on every target, the tests included. The code the macros write
/// compiles inside the test targets, so a check on them is a check on that code too.
/// - `ExistentialAny`: an existential is written `any Protocol`.
/// - `MemberImportVisibility`: a file imports the module whose members it uses,
///   instead of seeing them through another file's import.
var compilerChecks: [SwiftSetting] {
    [
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("MemberImportVisibility"),
    ]
}

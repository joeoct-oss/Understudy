// swift-tools-version: 6.0
//
//  Package.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import PackageDescription

// Measures what Understudy costs at run time: spy calls, waits, the test clock, the traits and the
// stub server.
// A package of its own that depends on Understudy by path, so no project that depends on
// Understudy resolves or builds it. Its benchmarks are tests, so the traits can run inside a real
// test, and they are built in debug, as a project builds its tests. `scripts/benchmark.sh` runs
// them and prints the table; run alone, each prints its own lines.
//
// Each suite is a test target of its own. Then a benchmark of a feature an older Understudy lacks
// stops only its own suite from building there, and not every benchmark. So a benchmark of a newer
// feature goes in a new suite, never in one that builds today with an older version.
let package = Package(
    name: "UnderstudyBenchmarks",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(name: "Understudy", path: "..")
    ],
    targets: [
        .target(name: "BenchmarkTable", swiftSettings: compilerChecks),
        .target(name: "BareSession", swiftSettings: compilerChecks),
    ]
        + corpus
        + suites.map { suite in
            .testTarget(
                name: suite.name,
                dependencies: ["BenchmarkTable"] + suite.helpers.map(Target.Dependency.init(stringLiteral:))
                    + suite.products.map { product in .product(name: product, package: "Understudy") },
                swiftSettings: compilerChecks
            )
        },
    swiftLanguageModes: [.v6]
)

/// A test target of benchmarks, and the products of Understudy it measures.
struct Suite {
    /// The target's name, which is its folder's name under `Tests/` too.
    let name: String
    /// The products of Understudy the target imports.
    let products: [String]
    /// The targets of this package the target imports besides `BenchmarkTable`.
    let helpers: [String]

    /// The suite in the target `name`, which measures `products` with the help of `helpers`.
    init(name: String, products: [String], helpers: [String] = []) {
        self.name = name
        self.products = products
        self.helpers = helpers
    }
}

/// The sources the macros' work and written code are measured on. They are a target so that the
/// compiler shows each is code a user could write. Left out when `BENCHMARK_SUITES` is set: an
/// older Understudy can't build the shapes it lacks.
var corpus: [Target] {
    guard Context.environment["BENCHMARK_SUITES"] == nil else {
        return []
    }
    return [
        .target(
            name: "Corpus",
            dependencies: [
                .product(name: "Understudy", package: "Understudy"),
                .product(name: "UnderstudySamples", package: "Understudy"),
            ],
            path: "Corpus",
            swiftSettings: compilerChecks
        )
    ]
}

/// Every suite, or only those `BENCHMARK_SUITES` names, with a comma between two. A comparison with
/// an older Understudy names the suites that version can build.
var suites: [Suite] {
    let every = [
        Suite(name: "SpyBenchmarks", products: ["Understudy"]),
        Suite(name: "WaitingBenchmarks", products: ["Understudy"]),
        Suite(name: "ClockBenchmarks", products: ["Understudy"]),
        Suite(name: "TraitBenchmarks", products: ["Understudy"]),
        Suite(name: "ArgumentBenchmarks", products: ["Understudy"]),
        Suite(name: "WrittenSpyBenchmarks", products: ["Understudy"]),
        Suite(name: "WorkingFakeBenchmarks", products: ["Understudy"]),
        Suite(name: "StreamFeedBenchmarks", products: ["Understudy"]),
        Suite(name: "SleeperBenchmarks", products: ["Understudy"]),
        Suite(name: "RequestBenchmarks", products: ["Understudy", "UnderstudyHTTP"], helpers: ["BareSession"]),
        Suite(name: "BodyBenchmarks", products: ["Understudy", "UnderstudyHTTP"], helpers: ["BareSession"]),
        Suite(name: "ServerClockBenchmarks", products: ["Understudy", "UnderstudyHTTP"]),
        Suite(name: "SampleBenchmarks", products: ["UnderstudySamples"]),
        Suite(name: "FixtureBenchmarks", products: ["Understudy"]),
        Suite(name: "ServerBenchmarks", products: ["Understudy", "UnderstudyHTTP"], helpers: ["BareSession"]),
    ]
    guard let named = Context.environment["BENCHMARK_SUITES"] else {
        return every
    }
    let names = named.split(separator: ",").map(String.init)
    return every.filter { suite in names.contains(suite.name) }
}

/// Checks the compiler makes on every target, as in the package's own Package.swift, so a file
/// that builds there builds here too.
/// - `ExistentialAny`: an existential is written `any Protocol`.
/// - `MemberImportVisibility`, from Swift 6.1: a file imports the module whose members it uses,
///   instead of seeing them through another file's import.
var compilerChecks: [SwiftSetting] {
    // `var` because Swift 6.1 and later add a feature below.
    var settings: [SwiftSetting] = [.enableUpcomingFeature("ExistentialAny")]
    // Swift 6.0 doesn't know the feature, and Swift 6.0 must still build the package.
    #if compiler(>=6.1)
        settings.append(.enableUpcomingFeature("MemberImportVisibility"))
    #endif
    return settings
}
